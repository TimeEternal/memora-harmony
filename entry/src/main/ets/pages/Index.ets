@Entry
@Component
struct Index {
  @State searchQuery: string = '';
  @State currentSpaceName: string = '全部空间';
  @State inboxCount: number = 2;

  build() {
    Column({ space: 12 }) {
      // Top header: Space switcher + settings
      Row() {
        Text(`${this.currentSpaceName} ▾`)
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
        Blank()
        Text('拾忆 Memora')
          .fontSize(14)
          .fontColor('#666666')
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12 })

      // Search bar pinned at top
      TextInput({ placeholder: '搜截图文字、备注、店名、口语印象…', text: this.searchQuery })
        .onChange((val: string) => {
          this.searchQuery = val;
        })
        .height(44)
        .margin({ left: 16, right: 16 })
        .borderRadius(12)
        .backgroundColor('#F3F4F6')

      // 24h Screenshot Inbox strip (zero-friction capture)
      if (this.inboxCount > 0) {
        Row() {
          Text(`刚截了 ${this.inboxCount} 张新图，要拾起吗？`)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
          Blank()
          Button('拾起')
            .height(30)
            .fontSize(12)
        }
        .width('92%')
        .padding(12)
        .borderRadius(12)
        .backgroundColor('#EEF6FF')
      }

      // Upcoming reminders preview
      Column({ space: 6 }) {
        Text('接下来')
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .width('100%')
        Text('• 12/26 19:00  预约湖畔双人餐（提前 1 天）')
          .fontSize(14)
          .width('100%')
      }
      .width('92%')
      .padding(12)
      .borderRadius(12)
      .backgroundColor('#FFFFFF')

      // Prototype capability hint
      Text('本地优先 · 华为账号/验证码登录 · 支持自带 Key 与共享空间')
        .fontSize(12)
        .fontColor('#888888')
        .margin({ top: 12 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F8F9FA')
  }
}
