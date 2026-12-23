<!-- keywords: 合并, 组合, 拼接, 多个文件, 一个 PDF, 图片转 PDF, 照片, 转换, 创建 PDF, combine, merge, join, append, several files, one PDF, images to PDF, pictures, photos, JPEG, PNG, HEIC, TIFF, convert, create PDF, bind -->
<!-- source: a4db8125f1cb -->

# 将多个文件合并为一个 PDF

你可以将多个 PDF 和图片制作成一个 PDF，也可以将单张图片转换为 PDF。被合并的文件本身不会更改。

1. 选取 File > Combine Files into PDF。无需打开任何文稿。
2. 将 PDF 和图片拖到列表中，或者点按 Add Files。
3. 将文件拖移到所需的顺序。你也可以右键点按文件来移动或移除它们。
4. 如果某个 PDF 已锁定，请点按 Enter Password。合并后的 PDF 不会有密码。若要添加密码，请参阅[密码和加密](passwords.md)。
5. 点按 Combine，然后选取存储位置。新 PDF 准备就绪后会打开。

若要将页面添加到已打开的文稿，请使用 [Insert Pages from PDF](pages.md#other-page-commands)。

## 图片

你可以添加 JPEG、PNG、HEIC、TIFF 和大多数其他类型的图片。每张图片会成为一页，而多页 TIFF 会成为多页。

在 **Page size for pictures** 下，选取：

- **A4 或 US Letter：** 图片会居中并在页面范围内尽可能大，页面方向会配合图片。小图片不会放大。
- **Same as Picture：** 页面与图片大小相同。

JPEG 图片会原样加入，没有画质损失。如果你的图片是扫描件，打开 PDF 后，VectorPDF 可以[识别其中的文本](scanned-pages.md)。

## 大纲

**Add each file's name to the outline** 会在[大纲](outline-and-thumbnails.md)中为每个文件添加一个条目，文件自己的大纲位于其下。关闭此选项则只保留各文件自己的大纲，依次排列。

## 会保留的内容

每个 PDF 的链接、注释、标记、表单栏和图层都会保留。如果两个表单中有同名的栏，其中一个会被重新命名，以便各自保留自己的值。

以下内容不会保留：

- **数字签名：** 签名仅适用于签署时所在的文件，因此在合并后的文件中无效。
- **页面标签：** 例如 i、ii、iii。页面从 1 开始编号。
- **附加的文件，** 除非它们附加在某个页面上。
- **尚未存储的更改：** 如果某个文稿已打开且有未存储的更改，请先存储。
