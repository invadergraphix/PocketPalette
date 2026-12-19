import Foundation
@main struct Check {
  static func main(){
    let suite="local.pocketpalette.names.test."+UUID().uuidString
    let d=UserDefaults(suiteName:suite)!
    defer {d.removePersistentDomain(forName:suite)}
    let names=LocalNames(defaults:d)
    for s in 0..<28 {
      names.save("  バンク \(s) ",for:NameTarget(slot:s,pad:nil))
      for i in 0..<16 {
        names.save("キック / SNARE \(s)-\(i)",for:NameTarget(slot:s,pad:i))
      }
    }
    let copy=LocalNames(defaults:d)
    for s in 0..<28 {
      assert(copy.name(s)=="バンク \(s)")
      for i in 0..<16 {assert(copy.name(s,pad:i)=="キック / SNARE \(s)-\(i)")}
    }
    copy.save("  ",for:NameTarget(slot:23,pad:0))
    assert(copy.name(23,pad:0)==nil && copy.name(23)=="バンク 23")
    print("PASS 28 banks / 448 pads / trim / erase")
  }
}
