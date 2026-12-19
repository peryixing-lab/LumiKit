const widgetStorage = new LocalStorage();

@Entry(widgetStorage)
@Component
struct WidgetCard {
  @LocalStorageProp('summaryLine') summaryLine: string = '无需账号 · 本地处理';
  @LocalStorageProp('latestFileName') latestFileName: string = '';
  @LocalStorageProp('pendingTasks') pendingTasks: number = 0;

  @Builder
  private quickAction(label: string, toolId: string) {
    Button(label, { type: ButtonType.Normal })
      .layoutWeight(1)
      .height(34)
      .fontSize(12)
      .fontWeight(FontWeight.Medium)
      .borderRadius(10)
      .backgroundColor($r('app.color.brand_soft'))
      .fontColor($r('app.color.brand'))
      .onClick(() => {
        postCardAction(this, {
          action: 'router',
          abilityName: 'EntryAbility',
          params: { lumiToolId: toolId }
        });
      })
  }

  build() {
    Column({ space: 8 }) {
      Row({ space: 6 }) {
        Text('集萤')
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
        Text(this.summaryLine)
          .fontSize(11)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .fontColor(this.pendingTasks > 0 ? $r('app.color.brand') : $r('app.color.text_secondary'))
          .layoutWeight(1)
      }
        .width('100%')
        .onClick(() => {
          postCardAction(this, {
            action: 'router',
            abilityName: 'EntryAbility',
            params: {}
          });
        })

      Row({ space: 8 }) {
        this.quickAction('文档扫描', 'doc-scan')
        this.quickAction('材料包', 'material-packs')
      }.width('100%').layoutWeight(1)

      Row({ space: 8 }) {
        this.quickAction('PDF 安全', 'pdf-protect')
        this.quickAction('图片压缩', 'image-compress')
      }.width('100%').layoutWeight(1)

      if (this.latestFileName) {
        Text('最近成果：' + this.latestFileName)
          .fontSize(10)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
          .onClick(() => {
            postCardAction(this, {
              action: 'router',
              abilityName: 'EntryAbility',
              params: { lumiToolId: 'file-workspace' }
            });
          })
      }
    }
      .width('100%')
      .height('100%')
      .padding(12)
      .backgroundColor($r('app.color.surface'))
  }
}
