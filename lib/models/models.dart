/// 数据层模型桶（barrel）。
///
/// 七个不可变模型：`Box` / `ImageComp` / `TextComp` / `MaskComp` / `SpineComp` /
/// `LayoutComp` / `Node`。全部只读，解析入口在 [Node.fromJson]。
library;

export 'box.dart';
export 'box_json.dart';
export 'image_comp.dart';
export 'layout_comp.dart';
export 'mask_comp.dart';
export 'node.dart';
export 'spine_comp.dart';
export 'text_comp.dart';
