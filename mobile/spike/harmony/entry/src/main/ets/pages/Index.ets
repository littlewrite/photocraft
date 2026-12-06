import native from 'libentry.so';

@Entry
@Component
struct Index {
  @State reply: number = -1;

  build() {
    Column() {
      Row({ space: 12 }) {
        Text('PhotoCraft Harmony Spike').fontSize(16).fontWeight(FontWeight.Medium)
        Button('Adjust -40').onClick(() => {
          this.reply = native.run('image.adjustments.brightnessContrast', '{"brightness":-40}')
        })
        Button('Undo').onClick(() => { this.reply = native.run('edit.undo', '{}') })
        Button('Redo').onClick(() => { this.reply = native.run('edit.redo', '{}') })
        Text(`ok=${this.reply}`).fontSize(12)
      }.height(44).padding({ left: 12, right: 12 })
      XComponent({ id: 'pcCanvas', type: 'surface', libraryname: 'entry' })
        .width('100%')
        .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
  }
}
