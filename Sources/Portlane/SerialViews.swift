import SwiftUI
import AppKit
import PortlaneCore
import Combine
import IOKit

// BSD callout devices represent the ports macOS actually makes available.
enum SerialDevices {
    static func catalog() -> [String:String] {
        var result:[String:String] = [:]
        var iterator:io_iterator_t=0
        if IOServiceGetMatchingServices(kIOMainPortDefault,IOServiceMatching("IOSerialBSDClient"),&iterator)==KERN_SUCCESS {
            defer { IOObjectRelease(iterator) }
            while true {
                let service=IOIteratorNext(iterator);if service==0 {break}
                defer { IOObjectRelease(service) }
                func property(_ key:String)->String? { IORegistryEntryCreateCFProperty(service,key as CFString,kCFAllocatorDefault,0)?.takeRetainedValue() as? String }
                if let path=property("IOCalloutDevice"),path.hasPrefix("/dev/cu.") {
                    result[path]=property("IOTTYDevice") ?? URL(fileURLWithPath:path).lastPathComponent
                }
            }
        }
        for name in (try? FileManager.default.contentsOfDirectory(atPath:"/dev")) ?? [] where name.hasPrefix("cu.") {
            let path="/dev/"+name;if result[path]==nil {result[path]=name}
        }
        return result
    }
    static func available() -> [String] { catalog().keys.sorted() }
    static func defaults() -> SerialProfile {
        var p=SerialProfile()
        if let data=UserDefaults.standard.data(forKey:"serialDefaults"), let saved=try? JSONDecoder().decode(SerialProfile.self,from:data) {p=saved}
        p.device="";return p
    }
}
struct SerialDeviceChoice: View {
    @Binding var device: String
    @State private var devices:[String:String]=[:]
    private let timer=Timer.publish(every:2,on:.main,in:.common).autoconnect()
    private var options:[(String,String)] {
        let entries=Array(Set(Array(devices.keys) + (device.isEmpty ? [] : [device]))).sorted()
        return [("","Select Serial Device")] + entries.map{ path in (path,devices[path].map{ name in "\(name) — \(path)" } ?? (path+" (Not Detected)"))}
    }
    var body:some View {
        FormChoice(title:"Serial Device",selection:$device,options:options)
            .onAppear{refresh()}.onReceive(timer){_ in refresh()}
    }
    private func refresh(){devices=SerialDevices.catalog()}
}
struct SerialParameters: View {
    @Binding var profile:SerialProfile
    var includeDevice=true
    @State private var customBaudText=""
    private var rates:[(Int,String)]{Array(Set(SerialProfile.rates + ((300...921600).contains(profile.baud) ? [profile.baud] : []))).sorted().map{($0,String($0))}}
    private var encoding:Binding<Int>{Binding(get:{profile.encoding ?? 0},set:{profile.encoding=$0})}
    private var dtr:Binding<Int>{Binding(get:{profile.dtr ?? 0},set:{profile.dtr=$0})}
    private var rts:Binding<Int>{Binding(get:{profile.rts ?? 0},set:{profile.rts=$0})}
    private let signals:[(Int,String)]=[(0,"Driver Default"),(1,"Assert"),(2,"Clear")]
    var body:some View {
        VStack(alignment:.leading,spacing:10){
            if includeDevice {FormRow("Serial Device"){SerialDeviceChoice(device:$profile.device)}}
            FormRow("Baud Rate"){FormChoice(title:"Baud Rate",selection:$profile.baud,options:rates)}
            FormRow("Custom Baud"){TextField("300–921600",text:Binding(get:{customBaudText},set:{text in customBaudText=text;profile.baud=Int(text) ?? 0}).singleLine(.digits)).lineLimit(1).portlaneField()}
            FormRow("Data Bits"){FormChoice(title:"Data Bits",selection:$profile.bits,options:(5...8).map{($0,String($0))})}
            FormRow("Parity"){FormChoice(title:"Parity",selection:$profile.parity,options:[(0,"None"),(1,"Odd"),(2,"Even")])}
            FormRow("Stop Bits"){FormChoice(title:"Stop Bits",selection:$profile.stops,options:[(1,"1"),(2,"2")])}
            FormRow("Flow Control"){FormChoice(title:"Flow Control",selection:$profile.flow,options:[(0,"None"),(1,"RTS/CTS"),(2,"XON/XOFF")])}
            FormRow("Encoding"){FormChoice(title:"Encoding",selection:encoding,options:[(0,"UTF-8"),(1,"ASCII")])}
            FormRow("DTR"){FormChoice(title:"DTR",selection:dtr,options:signals)}
            FormRow("RTS"){FormChoice(title:"RTS",selection:rts,options:signals)}.disabled(profile.flow==1)
            FormRow("Line Ending"){FormChoice(title:"Line Ending",selection:$profile.ending,options:[(0,"CR"),(1,"LF"),(2,"CRLF")])}
            FormRow("Local Echo") {
                Toggle("Enabled",isOn:$profile.echo).toggleStyle(PortlaneCheckboxStyle())
                    .accessibilityLabel("Local Echo").frame(height:FormMetrics.height,alignment:.leading)
            }
        }.onAppear{customBaudText=String(profile.baud)}.onChange(of:profile.baud){_,baud in if Int(customBaudText) != baud && baud != 0 {customBaudText=String(baud)}}.onChange(of:profile.flow){_,flow in if flow==1 {profile.rts=0}}
    }
}
struct SerialPreferences: View {
    @State private var profile=SerialDevices.defaults()
    @State private var devices=SerialDevices.available()
    private let timer=Timer.publish(every:2,on:.main,in:.common).autoconnect()
    var body:some View {
        VStack(alignment:.leading,spacing:12){
            Text("Defaults for new serial connections. Portlane uses macOS callout devices.").foregroundStyle(.secondary)
            SerialParameters(profile:$profile,includeDevice:false)
            PortlaneSurfaceDivider(); Text("Detected Devices").font(.headline)
            if devices.isEmpty {Text("No serial devices detected.").foregroundStyle(.secondary)}
            ForEach(devices,id:\.self){Text($0).font(.system(.caption,design:.monospaced))}
            Button("Refresh Devices"){devices=SerialDevices.available()}
            Text("Adapters without a native macOS driver may need their manufacturer's driver. DTR/RTS and custom baud rates require adapter support. Test Port may toggle control lines; use it only when safe for the connected equipment.").font(.caption).foregroundStyle(.secondary)
        }.onReceive(timer){_ in devices=SerialDevices.available()}.onChange(of:profile){_,p in var candidate=p;candidate.device="/dev/cu.defaults";if (try? candidate.validate()) != nil,let d=try? JSONEncoder().encode(p){UserDefaults.standard.set(d,forKey:"serialDefaults")}}
    }
}
