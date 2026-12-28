import SwiftUI
import PortlaneCore

struct TrustedHostsView:View {
    @Environment(\.dismiss) private var dismiss
    @State private var text=""
    @State private var query=""
    @State private var problem:String?
    @State private var pending:TrustedHosts.Entry?
    @State private var loaded=false
    @State private var pendingAll=false
    private var removableCount:Int {TrustedHosts.entries(text).filter(\.editable).count}
    private var entries:[TrustedHosts.Entry] {TrustedHosts.entries(text).filter {query.isEmpty || ($0.hosts+" "+$0.type+" "+HostKeyVerification.fingerprint($0.key)).localizedCaseInsensitiveContains(query)}}
    var body:some View {
        VStack(alignment:.leading,spacing:12){
            PortlanePopupHeader("Trusted Hosts")
            Text("Entries from ~/.ssh/known_hosts. Hashed names remain hashed. Global and custom trust files are managed by OpenSSH.").font(.caption).foregroundStyle(.secondary)
            TextField("Search Trusted Hosts…",text:$query.singleLine(.spaces)).lineLimit(1).portlaneField()
            if let problem {Text(problem).foregroundStyle(.red).font(.caption)}
            ScrollView {LazyVStack(alignment:.leading,spacing:10){
                ForEach(entries){entry in
                    HStack(alignment:.center,spacing:10){
                        PortlaneIcon(glyph:.shield,color:.secondary)
                        VStack(alignment:.leading,spacing:4){
                            Text(entry.hosts.hasPrefix("|1|") ? "Hashed Host — Line \(entry.line)":entry.hosts).font(.system(size:13,weight:.medium)).textSelection(.enabled)
                            Text(entry.type+" · "+HostKeyVerification.fingerprint(entry.key)).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                            if !entry.editable {Text("Protected Entry").font(.caption).foregroundStyle(.secondary)}
                        };Spacer();Button("Remove"){pending=entry}.disabled(!loaded || !entry.editable)
                    };PortlaneSurfaceDivider()
                }
                if entries.isEmpty {Text("No Matching Trusted Hosts").foregroundStyle(.secondary).frame(maxWidth:.infinity).padding(20)}
            }}
            if pendingAll {
                PortlaneSurfaceDivider();Text("Remove All Trusted Hosts").font(.headline)
                Text("Remove all \(removableCount) editable trusted host entries, including hidden search results? Host identities must be verified again. Protected CA, revoked and pattern entries will remain.").fixedSize(horizontal:false,vertical:true)
                PortlaneDialogActions(confirmTitle:"Remove All",destructive:true,defaultAction:false,cancel:{pendingAll=false},confirm:removeAll)
            } else if let entry=pending {
                PortlaneSurfaceDivider();Text("Remove Trusted Key?").font(.headline)
                Text("Remove this entire entry (line \(entry.line)), including all hostnames on it? The server will require verification again unless another matching trusted key exists.").fixedSize(horizontal:false,vertical:true)
                PortlaneDialogActions(confirmTitle:"Remove",destructive:true,defaultAction:false,cancel:{pending=nil},confirm:{remove(entry)})
            } else {
                PortlaneSurfaceDivider()
                HStack {Button("Refresh",action:refresh);Button("Remove All"){pendingAll=true}.portlanePrimaryAction(destructive:true).disabled(!loaded || removableCount==0);Spacer();Button("Close"){dismiss()}}
            }
        }.padding(PortlanePopupDesign.padding).frame(width:650,height:470).portlaneSheetSurface().buttonStyle(PortlaneButtonStyle(height:34)).onAppear(perform:refresh)
    }
    private func removeAll(){pendingAll=false;do{try HostKeyVerification.save(TrustedHosts.removingAllEditable(text),expected:text);refresh()}catch{problem=error.localizedDescription;loaded=false}}
    private func refresh(){do{text=try HostKeyVerification.read(HostKeyVerification.userFile);problem=nil;loaded=true}catch{problem=error.localizedDescription;loaded=false}}
    private func remove(_ entry:TrustedHosts.Entry){pending=nil;do{try HostKeyVerification.save(TrustedHosts.removing(text,entry:entry),expected:text);refresh()}catch{problem=error.localizedDescription;loaded=false}}
}
