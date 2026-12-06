import SwiftUI
@main struct NotchGeometryChecks {
 static func main() {
   for screen in [CGSize(width:1512,height:982),CGSize(width:1920,height:1080),CGSize(width:640,height:480),CGSize(width:320,height:400)] {
    let size = NotchPresentationGeometry.size(screen: screen)
    precondition(size.width > 0 && size.height > 0)
    precondition(size.width < screen.width && size.height < screen.height)
   }
   let large = NotchPresentationGeometry.size(screen: CGSize(width:1512,height:982))
   precondition(large.width > 580 && large.height > 225)
   print("PASS: geometry stays within normal and small display bounds")
  }
}