import Foundation

// Apple dışı platformlarda (Windows) Foundation'da olmayan küçük parçalar.
// CGPoint, CGSize, CGRect ve CGFloat açık kaynak Foundation'da da var; CGVector yok.

#if !canImport(CoreGraphics)
struct CGVector: Equatable, Hashable {
    var dx: CGFloat
    var dy: CGFloat
    init() { dx = 0; dy = 0 }
    init(dx: CGFloat, dy: CGFloat) { self.dx = dx; self.dy = dy }
    init(dx: Double, dy: Double) { self.dx = CGFloat(dx); self.dy = CGFloat(dy) }
    static let zero = CGVector()
}
#endif
