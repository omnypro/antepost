import SwiftUI

struct BeforeAfterView: View {
    let before: UIImage
    let after: UIImage
    @State private var split: CGFloat = 0.5

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Image(uiImage: after)
                    .resizable().scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height).clipped()
                Image(uiImage: before)
                    .resizable().scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height).clipped()
                    .mask(alignment: .leading) {
                        Rectangle().frame(width: geo.size.width * split)
                    }
                Rectangle()
                    .fill(.white)
                    .frame(width: 2)
                    .offset(x: geo.size.width * split - 1)
                Text("Before").font(.caption.bold()).padding(8)
                    .background(.black.opacity(0.5), in: Capsule()).padding(8)
                Text("After").font(.caption.bold()).padding(8)
                    .background(.black.opacity(0.5), in: Capsule()).padding(8)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                split = min(max(value.location.x / geo.size.width, 0), 1)
            })
        }
        .aspectRatio(after.size, contentMode: .fit)
        .background(Color.black)
    }
}
