<!-- keywords: 右键点按, 右键, 按住 Control 键点按, 上下文菜单, 快捷菜单, right-click, right click, Control-click, context menu, context menus, shortcut menu -->
<!-- source: 4b4d9042bc50 -->

# 右键菜单

右键点按或按住 Control 键点按，可以查看适用于指针下方内容的命令。出现的菜单取决于你点按的位置。在页面上的任何位置，菜单最后都有 Inspect，它会在 [Inspector](rulers-and-inspector.md#the-inspector) 中打开该处绘制的内容。

## 在文稿中

| 右键点按 | 命令 |
| --- | --- |
| 所选文本 | Copy Text、Look Up、Translate Selection、Start Speaking 或 Stop Speaking、Highlight、Underline、Strikethrough、Create Anchor、Create Anchor and Open in New Window、Open in New Window |
| 所选区域 | Highlight Area、Copy Extracted Text、Copy Screenshot、Save Screenshot As、Crop Page to Area、Create Anchor、Create Anchor and Open in New Window、Open in New Window |
| 链接 | Create Anchor、Create Anchor and Open in New Window、Open in New Window |
| 高亮、下划线或删除线 | Comments…，以及相应的 Remove 命令 |
| 文本框 | Comments…、Edit Text Box，以及删除命令 |
| 标注框 | Comments…、Edit Callout Note、Line Ending，以及删除命令 |
| 便笺，或矩形、椭圆或修订云的轮廓 | Comments… 和删除命令 |
| 线条或箭头 | Comments…、Line Ending 和删除命令 |
| 绘图、图章或测量结果 | Comments…，以及删除命令 |
| 多个所选注释中的一个 | Align（边缘和中心；三个或更多时为 Distribute）、显示数量的 Delete |
| 之前存储在文稿中或在其他 App 中创建的形状、云形、线条、便笺、图章或文本框 | Comments…、线条的 Line Ending，以及删除命令 |
| 之前存储在文稿中或在其他 App 中创建的高亮、绘图或测量 | Comments…，以及页面上其他位置的命令 |
| 页面上的其他任何位置 | Create Anchor、Create Anchor and Open in New Window、Open in New Window |

如果你右键点按纯文本引用，并且相关文稿已在其他标签页中打开，菜单还会提供[前往或查找该引用](cross-document-references.md)的命令。

在开启 SyncTeX 由 LaTeX 生成的 PDF 中，文稿中的每个菜单都以 **Show in Editor** 开头，它会打开你点按位置对应的[源代码行](latex.md)。

在带有[图层](layers.md)的文稿中，注释的菜单还包含 **Layer**，可将其移到另一个图层或不放在任何图层上。

## 在边栏中

| 右键点按 | 命令 |
| --- | --- |
| 大纲条目 | Create Anchor、Create Anchor and Open in New Window、Open in New Window、Add Entry After、Add Entry Inside、Rename、Go Here Instead、Move Up、Move Down、Indent、Outdent、Delete Entry、Build Outline from Headings。请参阅[编辑大纲](outline-and-thumbnails.md#edit-the-outline)。 |
| 缩略图 | Rotate Clockwise、Rotate Counterclockwise、Rotate 180°、Crop Page、Duplicate Page、Insert Blank Page、Insert Pages from PDF、Save selected page as a PDF、Export Page as Image、Move Page Up、Move Page Down、Delete Page。选择多个页面时，命令会显示页数，例如 Delete 3 Pages。请参阅[重新排列页面](pages.md)和[裁剪页面](crop-pages.md)。 |
| 搜索结果 | Create Anchor、Create Anchor and Open in New Window、Open in New Window |
| 搜索结果中的章节名称 | 它所属的各级章节（可前往其中任何一个），然后是 Show in Outline、Copy Section Path，以及 Hide Results 或 Show Results。请参阅[查看章节所在位置](search.md#see-where-a-section-is)。 |
| 锚点 | Open in New Window 或 Close Window、Copy Text、Copy Screenshot、Delete Anchor |
| Comments 标签页中的注释 | Show on Page、Comments…、Delete |
| Document 标签页中的图层 | Put New Annotations Here 或 Stop Putting New Annotations Here。请参阅[显示和隐藏图层](layers.md)。 |
| Document 标签页中的附件 | Quick Look、Open、Save As…，以及附加到页面的文件的 Show on Page。请参阅[附加到 PDF 的文件](attachments.md)。 |
| Document 标签页中的表单栏位 | Show on Page、Copy Name、Copy Value。请参阅[表单栏位、签名、链接和目标](document-tab.md)。 |
| Document 标签页中的签名 | Show on Page、Show Certificate。请参阅[进行数字签名和检查数字签名](digital-signatures.md)。 |
| Document 标签页中的链接 | Show on Page、Go to Destination 或 Open Link，以及网页链接的 Copy Address |
| Document 标签页中的目标 | Copy Name |

## 在窗口中

| 右键点按 | 命令 |
| --- | --- |
| 文稿标题或工具栏的空白部分 | 添加到 Favorites 或从中移除、Save All Open Tabs as a Group、Update Group “名称” with Open Tabs、Compare With（请参阅[比较两份文稿](compare-documents.md)），以及你的 Tab Groups 和 Favorites |
| Start 屏幕上的一行 | Open、Open in New Tab、Open in New Window、Show in Finder，以及 Remove 或 Delete |
| 程序坞中的 VectorPDF 图标 | 你打开的窗口及其标签页（请参阅[查找打开的窗口](tabs-and-windows.md#find-an-open-window)）、New Window 和 Open Recent |

某些命令仅在适用时才会出现。例如，Save All Open Tabs as a Group 需要有多个标签页，而在从锚点打开的窗口中无法使用锚点命令。
