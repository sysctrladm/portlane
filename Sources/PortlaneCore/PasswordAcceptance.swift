import Foundation

/// Session-local pending password; only an authenticated client callback may
/// commit it. Each subsequent password attempt replaces or clears the candidate.
public struct PasswordAcceptance {
    private var candidate: String?
    private var finished = false
    public init() {}
    public mutating func attempt(_ value:String?, save:Bool) {
        guard !finished else {return}
        candidate = save && value.map({!$0.isEmpty && $0.utf8.count<=4096 && AuthenticationPrompt.validResponse($0)}) == true ? value : nil
    }
    public mutating func authenticated()->String? {
        guard !finished else {return nil};finished=true;let result=candidate;candidate=nil;return result
    }
    public mutating func cancel() {finished=true;candidate=nil}
}
