import Foundation
// Simulates an archive written by v0.1.8 (legacy, non-secure API)
class AEMInstance: NSObject, NSCoding {
    override init() {}
    required init?(coder: NSCoder) {}
    func encode(with c: NSCoder) {
        c.encode("Name1", forKey: "id"); c.encode("Name1", forKey: "name")
        c.encode("AEM 5.4 or lower", forKey: "type"); c.encode("/x/aem.jar", forKey: "path")
        for k in ["hostName","contextPath","javaExecutable","userName","password","customJVMArgs"] { c.encode("v_"+k, forKey: k) }
        c.encode("Publish", forKey: "runMode"); c.encode("Number 3", forKey: "icon")
        c.encode(4503, forKey: "port"); c.encode(256, forKey: "maxPermSizeMB"); c.encode(true, forKey: "showIcon")
    }
}
NSKeyedArchiver.setClassName("aem_manager_osx.AEMInstance", for: AEMInstance.self)
let d = NSKeyedArchiver.archivedData(withRootObject: [AEMInstance()])
try! d.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
