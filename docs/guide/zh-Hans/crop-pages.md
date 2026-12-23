<!-- keywords: 裁剪, 裁剪页面, 裁切, 页边距, 空白边距, 去除白边, 页面大小, 扫描, crop, crop pages, trim, margins, cut, white space, blank margins, CropBox, page size, fit to content, uncrop, scan -->
<!-- source: 8dbfa8cf3ea9 -->

# 裁剪页面

裁剪会切掉页面的边缘，例如较宽的页边距或扫描件的深色边框，使剩余部分填满窗口。[存储](save.md)后，裁剪会成为文件的一部分。

> **重要：** 裁掉的内容只是被隐藏，并未移除。它仍在文件中，任何人都可以将其恢复。若要彻底移除内容，请将其[涂黑](redact.md)。

1. 选取 Edit > Crop Pages。你也可以右键点按边栏中的缩略图，然后选取 Crop Page。若要裁剪多个页面，请先选择它们的缩略图。
2. 设定要保留的部分。在预览中：
   - 拖移边缘或角。
   - 在裁剪框内拖移以移动它。
   - 在页面上拖移以重新开始。

   你也可以输入每一边要裁掉的量，或者点按 **Fit to Content** 裁掉空白页边距。
3. 在 Pages 下，选取当前页面、所选页面、所有页面或部分页面，例如奇数页或偶数页。
4. 点按 Crop。

裁剪量从整个页面的边缘开始测量，使用你为[状态栏](rulers-and-inspector.md)选取的单位。裁剪多个页面时，每个页面裁掉的量相同，而 Fit to Content 会保留所有这些页面上的全部内容。

## 裁剪到某个区域

按住 ⌥ 并在页面上拖移选择所需部分，右键点按该区域，然后选取 Crop Page to Area。Crop Pages 打开时会设好该区域，你可以再作调整。

## 恢复裁掉的内容

选取 Edit > Crop Pages，点按 **Whole Page**，选取页面，然后点按 Show Whole Page。这也适用于在其他 App 中裁剪的页面。

## 其他变化

- Edit > Undo 不会撤销裁剪，也不会撤销裁剪之前所做的更改。若要撤销裁剪，请按上文所述恢复完整页面。
- 搜索和文本选择会略过被裁掉的文本。而 Find & Redact 可以找到这些文本，方便你将其[移除](redact.md)。
- 你的[锚点](anchors.md)和参考线会保持在其标记的位置。
- 裁剪经过数字签名的文稿会被视为对文稿的更改。请参阅[检查数字签名](digital-signatures.md)。
