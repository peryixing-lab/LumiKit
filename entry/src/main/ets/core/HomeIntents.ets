export class LumiHomeIntent {
  id: string = '';
  title: string = '';
  subtitle: string = '';
  icon: string = '';
  routeKind: string = 'fileTool';
  toolId: string = '';
  flowKind: string = '';
  presetTargetMB: string = '';
  presetFormat: number = -1;
  presetQuality: number = 0;
}

export const HOME_INTENTS: LumiHomeIntent[] = [
  {
    id: 'scan-doc',
    title: '扫描纸质文档',
    subtitle: '裁边矫正，一键导出 PDF',
    icon: 'tool-doc-scan',
    routeKind: 'doc-scan',
    toolId: 'doc-scan',
    flowKind: '',
    presetTargetMB: '',
    presetFormat: -1,
    presetQuality: 0
  },
  {
    id: 'compress-pdf-2mb',
    title: 'PDF 压到 2 MB',
    subtitle: '自动预填 2 MB 目标上限',
    icon: 'tool-pdf-compress',
    routeKind: 'fileTool',
    toolId: 'pdf-compress',
    flowKind: '',
    presetTargetMB: '2',
    presetFormat: -1,
    presetQuality: 78
  },
  {
    id: 'protect-pdf',
    title: 'PDF 水印与加密',
    subtitle: '防外泄水印、手写签名与密码',
    icon: 'tool-pdf-protect',
    routeKind: 'pdf-protect',
    toolId: 'pdf-protect',
    flowKind: '',
    presetTargetMB: '',
    presetFormat: -1,
    presetQuality: 0
  },
  {
    id: 'shrink-photo',
    title: '图片压到 0.5 MB',
    subtitle: '转 JPEG 适配报名 / 上传',
    icon: 'tool-image-compress',
    routeKind: 'fileTool',
    toolId: 'image-compress',
    flowKind: '',
    presetTargetMB: '0.5',
    presetFormat: 1,
    presetQuality: 80
  }
];

export function findHomeIntent(id: string): LumiHomeIntent | undefined {
  return HOME_INTENTS.find((entry: LumiHomeIntent): boolean => entry.id === id);
}
