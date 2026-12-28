@main struct Preview {
    @MainActor static func main() {
        let calls = [
            CallCard.ContentState(title: "Appel vocal Joffre", body: "Avec Maxime, Dana et Alexis", hangUp: "Raccrocher", question: false),
            CallCard.ContentState(title: "Êtes-vous encore en appel ?", body: "Avec Maxime et Dana", hangUp: "Raccrocher", question: true),
            CallCard.ContentState(title: "Joffre voice call", body: "With Maxime, Dana and Alexis", hangUp: "Hang up", question: false)
        ]
        let sheet = VStack(spacing: 16) {
            ForEach(0..<3) { i in CallBanner(call: calls[i]).frame(width: 361).background(Color.felt, in: RoundedRectangle(cornerRadius: 24)) }
            VStack { HStack { PhoneMark(size: 40); CallWords(call: calls[0]); Spacer() }; HangUpButton(words: "Raccrocher", wide: true) }.padding(16).frame(width: 361).background(.black, in: RoundedRectangle(cornerRadius: 36))
        }.padding(20).background(Color.gray)
        let renderer = ImageRenderer(content: sheet)
        renderer.scale = 2
        let picture = NSBitmapImageRep(cgImage: renderer.cgImage!)
        try! picture.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "card.png"))
    }
}
