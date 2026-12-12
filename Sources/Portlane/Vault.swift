import Foundation
import AppKit
import SwiftUI
import CryptoKit
import LocalAuthentication
import Security
import Darwin
import PortlaneCore
import UniformTypeIdentifiers

/// Main-process-only local vault. No SecItem password storage or legacy lookup.
/// The only biometric secret on disk is an opaque Secure Enclave key blob.
final class LocalVault: ObservableObject {
    static let shared=LocalVault()
    static let didLock=Notification.Name("Portlane.Vault.DidLock")
    @Published private(set) var unlocked=false
    @Published private(set) var biometricEnabled=false
    @Published private(set) var created=false
    @Published private(set) var recoveryPending=false
    private var key:SymmetricKey?
    private var envelope:VaultEnvelope?
    private var records:[String:Data]=[:]
    private(set) var epoch=UUID()
    private var mutation=UUID()
    private var eventMonitor: Any?
    private var lastUse=ProcessInfo.processInfo.systemUptime
    private var lockFD:Int32 = -1
    private var timer:Timer?
    private var observers:[NSObjectProtocol]=[]
    private let directory=FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("Portlane/Vault",isDirectory:true)
    private var file:URL {directory.appendingPathComponent("credentials.vault")}
    private var backup:URL {directory.appendingPathComponent("credentials.previous.vault")}
    private var marker:URL {directory.appendingPathComponent(VaultJournal.markerName)}
    private let bioAAD=Data("Portlane vault v1 biometric key".utf8)
    private init() {
        created=Self.pathMayExist(file) || Self.pathMayExist(backup) || Self.pathMayExist(marker)
        recoveryPending=FileManager.default.fileExists(atPath:marker.path)
        if let e=try? Self.read(file) {biometricEnabled=e.biometric != nil}
        VaultAutoLockPreference.migrate(existingVault: created)
        let timer = Timer(timeInterval:1,repeats:true){[weak self] _ in self?.checkTimeout()}
        RunLoop.main.add(timer,forMode:.common)
        RunLoop.main.add(timer,forMode:.modalPanel)
        self.timer=timer
        eventMonitor=NSEvent.addLocalMonitorForEvents(matching:[.keyDown,.leftMouseDown,.rightMouseDown,.otherMouseDown,.leftMouseDragged,.rightMouseDragged,.scrollWheel]) { [weak self] event in
            guard let self else {return event}
            let wasUnlocked=self.unlocked
            self.checkTimeout()
            if wasUnlocked && !self.unlocked {return nil}
            if self.unlocked {
                self.touch()
                // The Settings panel is not a SwiftUI scene; route the shortcut
                // there and in native modal loops without depending on focus.
                let shouldLock = MainActor.assumeIsolated {
                    guard event.type == .keyDown, !event.isARepeat,
                          NSApp.modalWindow != nil || NSApp.keyWindow?.title == "Portlane Settings" else { return false }
                    let flags = event.modifierFlags
                    let pressed = ShortcutBinding.recorded(characters: event.charactersIgnoringModifiers ?? "", command: flags.contains(.command), shift: flags.contains(.shift), option: flags.contains(.option), control: flags.contains(.control))
                    let binding = ShortcutPreferences(stored: UserDefaults.standard.string(forKey: ShortcutPreferences.storageKey) ?? "{}").binding(for: .lockVault)
                    return !binding.isUnassigned && pressed == binding
                }
                if shouldLock {self.lock();return nil}
            }
            return event
        }
        observers.append(DistributedNotificationCenter.default().addObserver(forName:Notification.Name("com.apple.screenIsLocked"),object:nil,queue:.main){[weak self] _ in
            if VaultAutoLockPreference.shouldLockWithMac(), self?.unlocked == true {Diagnostics.shared.record(.vaultMacLock);self?.lock()}
        })
    }
    private static func pathMayExist(_ url:URL) -> Bool {
        var st=stat()
        if lstat(url.path,&st)==0 {return true}
        return errno != ENOENT
    }
    static func diagnosticEnvelopeStatus(root: URL) -> String {
        let url=root.appendingPathComponent("Vault/credentials.vault")
        guard pathMayExist(url) else {return "Skipped · No Active Vault"}
        return (try? read(url)) != nil ? "Passed · Envelope Only" : "Failed"
    }
    private static func read(_ url:URL)throws->VaultEnvelope {
        let fd=Darwin.open(url.path,O_RDONLY|O_NOFOLLOW|O_CLOEXEC|O_NONBLOCK)
        guard fd>=0 else {throw HostError.invalid("Cannot open the encrypted vault.")}
        let handle=FileHandle(fileDescriptor:fd,closeOnDealloc:true);defer{try? handle.close()}
        var st=stat()
        guard fstat(fd,&st)==0,(st.st_mode&S_IFMT)==S_IFREG,st.st_size>=0,st.st_size<=VaultCrypto.maxBytes else {throw HostError.invalid("Invalid vault file.")}
        let data=try handle.read(upToCount:VaultCrypto.maxBytes+1) ?? Data()
        return try VaultCrypto.decode(data)
    }
    private func acquire()throws {
        if lockFD>=0 {return}
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        var st=stat();guard lstat(directory.path,&st)==0,(st.st_mode&S_IFMT)==S_IFDIR,st.st_uid==getuid(),chmod(directory.path,0o700)==0 else {throw HostError.invalid("Unsafe vault directory.")}
        let fd=Darwin.open(directory.appendingPathComponent(".lock").path,O_RDWR|O_CREAT|O_NOFOLLOW|O_CLOEXEC,0o600)
        guard fd>=0 else {throw HostError.invalid("Cannot open the vault lock.")}
        guard fstat(fd,&st)==0,(st.st_mode&S_IFMT)==S_IFREG,st.st_uid==getuid(),flock(fd,LOCK_EX|LOCK_NB)==0 else {Darwin.close(fd);throw HostError.invalid("Another Portlane instance is using the vault.")}
        lockFD=fd
        // Never infer that a damaged vault is missing.
        created=Self.pathMayExist(file) || Self.pathMayExist(backup) || Self.pathMayExist(marker)
    }
    private func recoverPending(using verifiedKey:SymmetricKey?) throws {
        try VaultJournal.recover(active:file,backup:backup,marker:marker,recovery:{ url in
            var e=try Self.read(url)
            guard let verifiedKey else {throw HostError.invalid("Unlock the active vault before recovering its automatic backup.")}
            _ = try VaultCrypto.index(e,key:verifiedKey)
            e.biometric=nil;return try VaultCrypto.encode(e)
        })
        recoveryPending=false
    }
    private func finishRecovery() {
        do {try recoverPending(using:key)} catch {recoveryPending=true;Diagnostics.shared.record(.credentialWriteFailed,.warning)}
    }
    private func install(_ e:VaultEnvelope,_ k:SymmetricKey,_ r:[String:Data]) {
        envelope=e;key=k;records=r;created=true;unlocked=true;biometricEnabled=e.biometric != nil;epoch=UUID();touch()
    }
    private func touch(){lastUse=ProcessInfo.processInfo.systemUptime}
    private func checkTimeout(){if unlocked,VaultAutoLockPreference.shouldLockForInactivity(lastInteraction:lastUse,now:ProcessInfo.processInfo.systemUptime){Diagnostics.shared.record(.vaultInactivityLock);lock()}}
    func lock(){let wasUnlocked=unlocked;Credentials.clearStaged();key=nil;envelope=nil;records.removeAll();epoch=UUID();unlocked=false;if wasUnlocked {Diagnostics.shared.record(.vaultLocked);NotificationCenter.default.post(name:Self.didLock,object:nil)}}
    func has(_ account:String)->Bool {checkTimeout();return unlocked && records[account] != nil}
    func mayHave(_ account:String)->Bool {checkTimeout();return created && (!unlocked || records[account] != nil)}
    func password(_ account:String)throws->String? {
        checkTimeout();guard let key else {throw HostError.invalid("The credential vault is locked.")}
        return try records[account].map{try VaultCrypto.decryptPassword($0,account:account,key:key)}
    }
    private func persist(_ next:VaultEnvelope)throws {
        try acquire();try recoverPending(using:key);let data=try VaultCrypto.encode(next)
        // Retire legacy restore snapshots on the next successful mutation. They
        // can contain obsolete passwords or a revoked biometric wrapping key.
        let legacy=directory.appendingPathComponent("credentials.before-restore.vault")
        if unlink(legacy.path) != 0 && errno != ENOENT {throw HostError.invalid("Cannot retire the old restore backup.")}
        var recovery=next;recovery.biometric=nil
        let complete:Bool
        do {complete=try VaultJournal.commit(active:file,backup:backup,marker:marker,next:data,recovery:VaultCrypto.encode(recovery))}
        catch {recoveryPending=FileManager.default.fileExists(atPath:marker.path);throw error}
        recoveryPending = !complete
        if !complete {Diagnostics.shared.record(.credentialWriteFailed,.warning)}
        mutation=UUID()
    }
    func save(_ password:String,account:String)throws {
        checkTimeout();guard let key,var e=envelope else {throw HostError.invalid("The credential vault is locked.")}
        var next=records;next[account]=try VaultCrypto.encryptPassword(password,account:account,key:key)
        guard next.count<=20000 else {throw HostError.invalid("The vault is full.")}
        e.encryptedIndex=try VaultCrypto.encryptIndex(next,key:key);try persist(e);records=next;envelope=e
    }
    private var cleanupFile:URL { directory.appendingPathComponent(DeferredCredentialCleanup.name) }
    func deferRemoval(_ account:String)throws {
        try acquire();guard created else{return}
        var pending=try DeferredCredentialCleanup.read(cleanupFile);pending.insert(account)
        try DeferredCredentialCleanup.write(pending,to:cleanupFile)
    }
    func pruneObsolete(_ live:[UUID:String])throws {
        guard created else{return}
        // Do not acquire a vault lock during workspace loading if the vault is locked.
        // A live identity is never deleted by an older queued request.
        guard unlocked,let key,var e=envelope else{return}
        let pending=try DeferredCredentialCleanup.read(cleanupFile)
        let next=records.filter { account,_ in DeferredCredentialCleanup.retain(account:account,live:live,pending:pending) }
        if next.count != records.count {
            e.encryptedIndex=try VaultCrypto.encryptIndex(next,key:key);try persist(e);records=next;envelope=e
        }
        if !pending.isEmpty {try DeferredCredentialCleanup.write([],to:cleanupFile)}
    }
    func prepareCreate(password:String)throws->VaultModalWork {
        try acquire();guard !created else {throw HostError.invalid("The vault already exists.")}
        let expected=epoch
        return {
            let k=SymmetricKey(size:.bits256),e=try VaultCrypto.create(password:password,key:k)
            return {
                guard self.epoch==expected,!self.created else {throw HostError.invalid("Vault changed or locked during creation. Try again.")}
                try self.persist(e);self.install(e,k,[:]);Diagnostics.shared.record(.vaultCreated);Credentials.pruneObsolete()
            }
        }
    }
    func prepareUnlock(password:String)throws->VaultModalWork {
        try acquire();let expected=epoch,revision=mutation,url=file
        return {
            let e:VaultEnvelope,k:SymmetricKey,r:[String:Data]
            do {e=try Self.read(url);k=try VaultCrypto.unlock(e,password:password);r=try VaultCrypto.index(e,key:k)}
            catch {throw HostError.invalid("Could not unlock the vault. Check your Master Password or restore an encrypted backup.")}
            return {
                guard self.epoch==expected,self.mutation==revision,self.created else {throw HostError.invalid("Vault locked or changed during authentication. Try again.")}
                self.install(e,k,r);Diagnostics.shared.record(.vaultUnlocked);self.finishRecovery();Credentials.pruneObsolete()
            }
        }
    }
    var touchIDAvailable:Bool {var error:NSError?;return SecureEnclave.isAvailable && LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,error:&error)}
    private func biometricKey(_ shared:SharedSecret)->SymmetricKey {shared.hkdfDerivedSymmetricKey(using:SHA256.self,salt:Data("Portlane biometric v1".utf8),sharedInfo:bioAAD,outputByteCount:32)}
    func unlockBiometric()throws {
        try acquire();let e=try Self.read(file);guard let b=e.biometric,touchIDAvailable else {throw HostError.invalid("Touch ID is unavailable. Use your master password.")}
        let originalEpoch = epoch, originalMutation=mutation
        let context=LAContext();context.localizedReason="Unlock the Portlane Credential Vault";context.localizedFallbackTitle="";defer{context.invalidate()}
        let privateKey=try SecureEnclave.P256.KeyAgreement.PrivateKey(dataRepresentation:b.privateKey,authenticationContext:context)
        let publicKey=try P256.KeyAgreement.PublicKey(x963Representation:b.ephemeralPublicKey)
        let wrap=biometricKey(try privateKey.sharedSecretFromKeyAgreement(with:publicKey))
        var raw=try VaultCrypto.open(b.wrappedKey,key:wrap,aad:bioAAD);defer{raw.resetBytes(in:0..<raw.count)}
        guard raw.count==32 else {throw HostError.invalid("Invalid biometric vault key.")}
        let k=SymmetricKey(data:raw),r=try VaultCrypto.index(e,key:k)
        guard epoch == originalEpoch, mutation == originalMutation else { throw HostError.invalid("Vault locked or changed during Touch ID authentication.") }
        install(e,k,r);Diagnostics.shared.record(.vaultTouchIDPassed);finishRecovery();Credentials.pruneObsolete()
    }
    func prepareBiometric(_ enabled:Bool,password:String)throws->VaultModalWork {
        checkTimeout();guard let key,let original=envelope else {throw HostError.invalid("Unlock the vault first.")}
        let originalEpoch=epoch,originalMutation=mutation
        return {
            let verified=try VaultCrypto.unlock(original,password:password);_ = try VaultCrypto.index(original,key:verified)
            return {
                guard self.unlocked,self.epoch==originalEpoch,self.mutation==originalMutation else {throw HostError.invalid("Vault locked or changed during authorization.")}
                var e=original
                if enabled {
                    guard self.touchIDAvailable else {throw HostError.invalid("Touch ID is unavailable on this Mac.")}
                    var error:Unmanaged<CFError>?
                    guard let control=SecAccessControlCreateWithFlags(nil,kSecAttrAccessibleWhenUnlockedThisDeviceOnly,[.privateKeyUsage,.biometryCurrentSet],&error) else {throw HostError.invalid("Cannot configure Touch ID protection.")}
                    let context=LAContext();context.localizedReason="Enable Touch ID for the Portlane vault";context.localizedFallbackTitle="";defer{context.invalidate()}
                    let enclave=try SecureEnclave.P256.KeyAgreement.PrivateKey(accessControl:control,authenticationContext:context)
                    let ephemeral=P256.KeyAgreement.PrivateKey()
                    let wrap=self.biometricKey(try enclave.sharedSecretFromKeyAgreement(with:ephemeral.publicKey))
                    e.biometric=VaultEnvelope.Biometric(privateKey:enclave.dataRepresentation,ephemeralPublicKey:ephemeral.publicKey.x963Representation,wrappedKey:try VaultCrypto.seal(key.withUnsafeBytes{Data($0)},key:wrap,aad:self.bioAAD))
                } else {e.biometric=nil}
                guard self.unlocked,self.epoch==originalEpoch,self.mutation==originalMutation else {throw HostError.invalid("Vault locked during authorization.")}
                try self.persist(e);self.envelope=e;self.biometricEnabled=enabled;self.epoch=UUID()
            }
        }
    }
    func preparePasswordChange(old:String,new:String)throws->VaultModalWork {
        checkTimeout();guard let key,let e=envelope else {throw HostError.invalid("Unlock the vault first.")}
        let original=records,expected=epoch,revision=mutation
        return {
            let verified=try VaultCrypto.unlock(e,password:old);_ = try VaultCrypto.index(e,key:verified)
            let newKey=SymmetricKey(size:.bits256);var updated:[String:Data]=[:]
            for (account,data) in original {updated[account]=try VaultCrypto.encryptPassword(VaultCrypto.decryptPassword(data,account:account,key:key),account:account,key:newKey)}
            let next=try VaultCrypto.create(password:new,key:newKey,records:updated)
            return {
                guard self.unlocked,self.epoch==expected,self.mutation==revision else {throw HostError.invalid("Vault changed or locked during password change. Try again.")}
                try self.persist(next);Credentials.clearStaged();self.install(next,newKey,updated)
            }
        }
    }
    func export(to url:URL)throws {
        try acquire();var e=try Self.read(file);e.biometric=nil // portable only by master password
        let parent=url.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL.path
        let vaultRoot=directory.resolvingSymlinksInPath().standardizedFileURL.path
        guard parent != vaultRoot,!parent.hasPrefix(vaultRoot+"/") else {throw HostError.invalid("Choose a different backup destination.")}
        try PrivateFile.write(VaultCrypto.encode(e),to:url)
    }
    func prepareRestore(from url:URL,password:String,currentPassword:String?)throws->VaultModalWork {
        try acquire()
        let expected=epoch,revision=mutation,replacing=created,currentURL=file
        return {
            // Verify the current on-disk vault before even decrypting the backup.
            var currentKey:SymmetricKey?
            let (e,k,r)=try VaultCommit.authorizeRestore(existing:replacing,verifyCurrent:{
                guard let currentPassword else {throw HostError.invalid("Current Master Password is required.")}
                let current=try Self.read(currentURL)
                do {let verified=try VaultCrypto.unlock(current,password:currentPassword);_ = try VaultCrypto.index(current,key:verified);currentKey=verified}
                catch {throw HostError.invalid("Could not verify the current Master Password. The vault has not been replaced.")}
            },verifyBackup:{
                var e=try Self.read(url);let k=try VaultCrypto.unlock(e,password:password),r=try VaultCrypto.index(e,key:k)
                for (account,data) in r {_ = try VaultCrypto.decryptPassword(data,account:account,key:k)}
                e.biometric=nil;return (e,k,r)
            })
            return {
                guard self.epoch==expected,self.mutation==revision,self.created==replacing else {throw HostError.invalid("Vault changed or locked during restoration. Try again.")}
                try self.recoverPending(using:currentKey);try self.persist(e);Credentials.clearStaged();self.install(e,k,r);Diagnostics.shared.record(.vaultUnlocked);self.finishRecovery();Credentials.pruneObsolete()
            }
        }
    }
    /// The master password is required even after biometric authentication.
    func prepareRemoval(password:String)throws->VaultModalWork {
        try acquire();guard created else {throw HostError.invalid("The credential vault does not exist.")}
        let expected=epoch,revision=mutation,url=file
        return {
            let current=try Self.read(url)
            let verified:SymmetricKey
            do {verified=try VaultCrypto.unlock(current,password:password)}
            catch {throw HostError.invalid("Incorrect Master Password. The vault has not been removed.")}
            _ = try VaultCrypto.index(current,key:verified)
            return {
                guard self.epoch==expected,self.mutation==revision,self.created else {throw HostError.invalid("Vault changed or locked during removal. Try again.")}
                try VaultRemoval.removeFiles(in:self.directory){}
                self.created=false;self.biometricEnabled=false;self.recoveryPending=false;self.mutation=UUID();self.lock()
            }
        }
    }
    // Only the application access page may unlock the vault.
    func ensureUnlocked(createIfMissing:Bool)throws->Bool {
        checkTimeout();return unlocked
    }

}

@MainActor struct VaultPreferences:View {
    @ObservedObject private var vault=LocalVault.shared
    @AppStorage(VaultAutoLockPreference.masterKey) private var autoLock=false
    @AppStorage("vaultLockMinutes") private var minutes=0
    @AppStorage(VaultAutoLockPreference.key) private var lockMac=true
    @AppStorage("deleteHostCredentials") private var remove=true
    var body:some View {
        HStack(spacing:12){PortlaneIcon(glyph:vault.unlocked ? .unlock : .lock,color:.primary);VStack(alignment:.leading){Text("Credential Vault").font(.headline);Text(vault.unlocked ? "Unlocked":vault.created ? "Locked":"Not Created").foregroundStyle(.secondary)};Spacer();Button(vault.unlocked ? "Lock Vault":vault.created ? "Unlock Vault":"Create Vault"){perform{if vault.unlocked{vault.lock()}else{_ = try vault.ensureUnlocked(createIfMissing:true)}}}}
        PortlaneSurfaceDivider()
        Text("Authentication").font(.headline)
        HStack(alignment:.center,spacing:12) {
            Toggle("Unlock With Touch ID",isOn:Binding(get:{vault.biometricEnabled},set:{value in perform{
                guard try vault.ensureUnlocked(createIfMissing:false) else{return}
                _ = PortlaneModal.preparedPasswords(title:value ? "Enable Touch ID":"Disable Touch ID",detail:value ? "Confirm your master password to enable Touch ID.":"Confirm your master password.",fields:["Master Password"],action:"Confirm",authenticationCard:value) { values in
                    try vault.prepareBiometric(value,password:values[0])
                }
            }})).toggleStyle(PortlaneCheckboxStyle()).disabled(!vault.created || (!vault.touchIDAvailable && !vault.biometricEnabled))
            Spacer(minLength:8)
            Button("Change Master Password"){perform{
                guard try vault.ensureUnlocked(createIfMissing:false) else{return}
                _ = PortlaneModal.preparedPasswords(title:"Change Master Password",detail:"Touch ID must be enabled again after changing the master password. Older exported backups retain their original password.",fields:["Current Master Password","New Master Password","Confirm New Master Password"],action:"Change Password") { v in
                    if let error=VaultPasswordPolicy.confirmationError(v[1],v[2]) {throw HostError.invalid(error)}
                    return try vault.preparePasswordChange(old:v[0],new:v[1])
                }
            }}.disabled(!vault.created)
        }
        Text("Use your fingerprint to unlock the vault instead of entering the master password.")
            .font(.caption).foregroundStyle(.secondary).padding(.leading,FormMetrics.checkboxSize+FormMetrics.checkboxSpacing)
        PortlaneSurfaceDivider();autoLockSettings
        PortlaneSurfaceDivider();Text("Credentials").font(.headline)
        Toggle("Remove Credentials When Deleting Hosts",isOn:$remove).toggleStyle(PortlaneCheckboxStyle())
        Text("Passwords are saved or updated only after successful direct SSH password authentication. Other authentication responses are never saved.").font(.caption).foregroundStyle(.secondary)
        PortlaneSurfaceDivider();Text("Backup & Restore").font(.headline)
        if vault.recoveryPending {Text("Automatic vault backup recovery is pending. Unlock the vault to retry; keep an exported encrypted backup.").font(.caption).foregroundStyle(.orange)}
        Button("Export Encrypted Vault"){perform{let panel=NSSavePanel();panel.nameFieldStringValue="Portlane-Credentials.vault";if panel.runModal() == .OK,let url=panel.url{try vault.export(to:url)}}}.disabled(!vault.created)
        Button("Restore Encrypted Vault"){perform{
            let panel=NSOpenPanel();panel.allowsMultipleSelection=false;panel.canChooseDirectories=false
            guard panel.runModal() == .OK,let url=panel.url else{return}
            let replacing=vault.created
            _ = PortlaneModal.preparedPasswords(title:"Restore Encrypted Vault",detail:replacing ? "Replace the current vault? Enter both master passwords. Export the current vault first if you want to keep it." : "Enter the backup’s master password.",fields:replacing ? ["Current Master Password","Backup Master Password"] : ["Backup Master Password"],action:"Restore",destructive:true) { values in
                try vault.prepareRestore(from:url,password:values[replacing ? 1 : 0],currentPassword:replacing ? values[0] : nil)
            }
        }}
        PortlaneSurfaceDivider();Text("Remove Vault").font(.headline)
        Text("Remove the local vault and its automatic backups. Saved hosts and exported backups are not removed.").font(.caption).foregroundStyle(.secondary)
        Button("Remove Vault") { perform {
            _ = PortlaneModal.preparedPasswords(title:"Remove Credential Vault?",detail:"All locally saved passwords and automatic vault backups will be removed. Hosts, folders and active connections will remain. Enter your master password to confirm. Exported backups are not removed.",fields:["Master Password"],action:"Remove Vault",destructive:true) { values in
                try vault.prepareRemoval(password:values[0])
            }
        }}.portlanePrimaryAction(destructive:true).disabled(!vault.created)
        PortlaneSurfaceDivider();FormRow("Storage"){Text("Local Only").foregroundStyle(.secondary)};FormRow("Encryption"){Text("AES-256-GCM").foregroundStyle(.secondary)};FormRow("Key Derivation"){Text("PBKDF2-HMAC-SHA256").foregroundStyle(.secondary)}
    }
    @ViewBuilder private var autoLockSettings:some View {
        Text("Auto Lock").font(.headline)
        Toggle("Enable Auto Lock",isOn:$autoLock).toggleStyle(PortlaneCheckboxStyle())
        VStack(alignment:.leading,spacing:12) {
            FormRow("Lock Vault After"){FormChoice(title:"Lock Vault After",selection:$minutes,options:[(5,"5 Minutes"),(15,"15 Minutes"),(30,"30 Minutes"),(60,"1 Hour"),(240,"4 Hours"),(0,"Never")])}
            Toggle("Lock When Mac Is Locked",isOn:$lockMac).toggleStyle(PortlaneCheckboxStyle())
        }.padding(.leading,FormMetrics.checkboxSize+FormMetrics.checkboxSpacing).disabled(!autoLock)
        Text("Manual locking and authentication at launch remain available. Never disables inactivity locking only.").font(.caption).foregroundStyle(.secondary)
    }
    // Let the SwiftUI button/binding transaction finish before entering an AppKit modal loop.
    private func perform(_ operation:@escaping ()throws->Void){
        DispatchQueue.main.async { guard vault.unlocked else {return}; do{try operation()}catch{Diagnostics.shared.record(.vaultMutationFailed,.error);PortlaneModal.notice(title:"Credential Vault",message:error.localizedDescription)} }
    }
}
