import AppKit
import Foundation
import Darwin

struct WorkspacePromptRequest: Codable {
    var kind:String
    var prompt:String
    var hint:String
    var offerSave=false
    var parent:Int32
    var fingerprint=""
    var previous:[String]=[]
    var aliases:[String]=[]
    var helperPID=getpid()
    var issuedAt=ProcessInfo.processInfo.systemUptime
}
struct WorkspacePromptReply: Codable {
    var response:String?=nil
    var remember=false
}

/// A private, token-authenticated socket transports prompts to the workspace.
/// Only the helper waits; the workspace uses native asynchronous sheets.
enum WorkspacePromptBridge {
    @MainActor private static weak var workspace:NSWindow?
    @MainActor private static var broker:PasswordBroker?
    @MainActor static func register(_ window:NSWindow) { workspace=window }
    @MainActor static func environment(_ env:inout [String:String]) throws {
        if broker == nil {
            broker=try PasswordBroker(password:nil,expected:"",dialogHandler:{ text in
                guard let request=try? JSONDecoder().decode(WorkspacePromptRequest.self,from:Data(text.utf8)),request.parent>1 else{return nil}
                let result=PromptResult()
                DispatchQueue.main.async {
                    guard let window=workspace,window.isVisible,!window.isMiniaturized,LocalVault.shared.unlocked,NSApp.modalWindow == nil,kill(request.parent,0)==0,kill(request.helperPID,0)==0,ProcessInfo.processInfo.systemUptime-request.issuedAt<300 else {result.finish(.init());return}
                    var parent=window
                    while let sheet=parent.attachedSheet {parent=sheet}
                    if request.kind == "authentication" {AuthenticationDialog.present(request,on:parent,complete:result.finish)}
                    else if request.kind == "hostKey" {HostKeyDialog.present(request,on:parent,complete:result.finish)}
                    else {result.finish(.init())}
                }
                result.signal.wait()
                return (try? JSONEncoder().encode(result.reply)).flatMap{String(data:$0,encoding:.utf8)}
            })
        }
        env["PORTLANE_ASKPASS_UI_SOCKET"]=broker?.path
        env["PORTLANE_ASKPASS_UI_TOKEN"]=broker?.token
    }
    static func request(_ request:WorkspacePromptRequest)->WorkspacePromptReply? {
        let env=ProcessInfo.processInfo.environment
        guard let path=env["PORTLANE_ASKPASS_UI_SOCKET"],let token=env["PORTLANE_ASKPASS_UI_TOKEN"],let data=try? JSONEncoder().encode(request),let text=String(data:data,encoding:.utf8),let response=PasswordBroker.request(path:path,token:token,prompt:text,timeout:310) else{return nil}
        return try? JSONDecoder().decode(WorkspacePromptReply.self,from:Data(response.utf8))
    }
    @MainActor static func present(_ panel:NSPanel,on parent:NSWindow,request:WorkspacePromptRequest,complete:@escaping (Bool)->Void) {
        panel.level = .normal
        panel.isMovable=false
        let deadline=request.issuedAt+300
        let timer=Timer(timeInterval:0.25,repeats:true){_ in
            MainActor.assumeIsolated {
                if kill(request.parent,0) != 0 || kill(request.helperPID,0) != 0 || ProcessInfo.processInfo.systemUptime>=deadline || !parent.isVisible || !LocalVault.shared.unlocked {
                    if parent.attachedSheet === panel {parent.endSheet(panel,returnCode:.cancel)}
                }
            }
        }
        parent.beginSheet(panel){code in
            timer.invalidate();panel.orderOut(nil);panel.contentView=nil;panel.close();complete(code == .OK && kill(request.parent,0)==0)
        }
        RunLoop.main.add(timer,forMode:.common)
    }
    private final class PromptResult:@unchecked Sendable {
        let signal=DispatchSemaphore(value:0)
        var reply=WorkspacePromptReply()
        func finish(_ value:WorkspacePromptReply){reply=value;signal.signal()}
    }
}
