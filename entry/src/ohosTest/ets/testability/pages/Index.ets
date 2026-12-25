@Entry
@Component
struct Index {
  build() {
    Column({ space: 12 }) {
      Text('宿舍智控台').fontSize(24).fontWeight(FontWeight.Bold)
      Text('正在验证规则引擎和存档…').fontSize(15)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }
}
