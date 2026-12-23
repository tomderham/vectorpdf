<!-- keywords: 搜索, 查找, 查找下一个, 区分大小写, 全字匹配, 智能搜索, 忽略的模式, 正则表达式, 标签, 最近搜索, 搜索历史, 章节, 大纲, 目录, 右侧, 大纲旁边, 移动搜索, 所有标签页, 每个标签页, 其他标签页, 下一章节, 上一章节, 仅章节, 折叠, 隐藏结果, 在所有标签页中查找, 相关性, 最相关, 合并章节, 相同编号, 缺少结果, 无结果, 章节路径, 层级, 在大纲中显示, 修正案, 标准, search, find, find next, match case, whole word, smart search, ignored patterns, regular expression, regex, tags, recent searches, search history, section, outline, table of contents, right side, beside the outline, move search, all tabs, every tab, other tabs, next section, previous section, sections only, collapse, hide results, find in all tabs, relevance, ranked, most relevant, combine sections, same number, missing results, no results, section path, breadcrumb, hierarchy, show in outline, amendment, standard, PDF -->
<!-- source: 2b01b586ba7a -->

# 搜索文稿

## 查找文本

1. 按下 ⌘F。VectorPDF 会在边栏中显示 Search 标签页；如果你已将它[移到窗口右侧](#see-results-beside-the-outline)，则会显示在右侧。
2. 键入要查找的内容。结果一经找到就会显示，并从你当前所在的页面开始。

结果按页面列出，每个结果附有周围的文本，文稿中的每个匹配项都会高亮显示。在带有[大纲](outline-and-thumbnails.md)的文稿中，结果还会按所在章节分组。在你滚动浏览某个章节的结果时，章节名称会一直停留在列表顶部。要查看[它属于哪些上级章节](#see-where-a-section-is)，请将指针悬停在名称上，或右键点按名称。

## 在结果之间移动

| 若要 | 请执行以下操作 |
| --- | --- |
| 前往下一个结果 | 按下 Return 键或 ⌘G，或者点按下箭头 |
| 前往上一个结果 | 按下 ⇧Return 或 ⇧⌘G，或者点按上箭头 |
| 前往任一结果 | 点按它 |
| 逐个浏览列表 | 点按一个结果，然后按下箭头键 |
| 前往下一章节的第一个结果 | 按下 ⌥⌘G 或 ⌥Return，或者在列表中按住 ⌥ 并按下箭头键 |
| 前往上一章节的第一个结果 | 按下 ⇧⌥⌘G 或 ⇧⌥Return |
| 前往某个章节的第一个结果 | 点按章节名称 |

右键点按结果可[从中创建锚点](anchors.md)，或者在新窗口中打开它。

### 查看章节所在位置 {#see-where-a-section-is}

在结果中右键点按章节名称，即可查看它在大纲中的位置：从上到下依次是它所属的各级章节，最后是该章节本身。选取其中一个即可前往其标题。菜单中还有：

- **Show in Outline：** 在边栏中打开大纲并选择该章节，页面不会移动。
- **Copy Section Path：** 拷贝所有层级的名称。
- **Hide Results** 或 **Show Results：** 在列表中收起或展开该章节的结果。

你也可以将指针悬停在名称上来查看同样的路径。当多个标签页中的章节[合并显示](#standards-and-their-amendments)时，菜单会列出每个标签页的路径。

### 仅查看章节 {#see-just-the-sections}

当搜索找到很多结果时，在包含结果的章节之间移动可能更方便。点按章节名称旁边的三角形可隐藏或显示其结果；名称旁边的数字表示结果数量。要隐藏所有章节的结果，请点按搜索栏旁边的选项按钮，选取 Show Sections Only，然后打开你想查看的章节。当前结果所在的章节在其结果隐藏时会高亮显示。

## 在大纲旁边查看结果 {#see-results-beside-the-outline}

要同时查看结果和大纲，请点按搜索栏旁边的选项按钮，然后选取 Show Search on Right。Search 会移到窗口右侧，边栏则显示大纲；如果文稿没有大纲，则显示页面缩略图。每个有结果的大纲条目都会显示结果数量，包含当前结果的章节的数量会高亮显示。子章节处于隐藏状态的章节也会计入其中的结果。点按大纲条目后，页面会显示该章节的标题，结果列表会滚动到该章节的结果（如果该章节本身没有结果，则滚动到其子章节的结果）；在你点按某个结果之前，当前结果保持不变。

窗口中的所有标签页都会将 Search 放在同一侧：在一个标签页中移动它，其他标签页中也会随之移动。新窗口会将 Search 放在你上次移到的位置，[标签页组](favorites-and-tab-groups.md#tab-groups)则会记住其窗口中 Search 所在的一侧。要把它放回边栏，请再次选取 Show Search on Right 将其关闭。当它在右侧时，要隐藏它，请点按旁边的关闭按钮（×）。要再次显示它，请按下 ⌘F 或点按边栏顶部的 Search 按钮。

Search 与 [Inspector](rulers-and-inspector.md#the-inspector) 共用窗口右侧。两者都打开时，使用顶部的 Search 和 Inspector 按钮在它们之间切换。

## 搜索窗口中的所有标签页 {#search-all-the-tabs-in-a-window}

要搜索在窗口中以标签页打开的所有文稿：

1. 按下 ⇧⌘F，或选取 Edit > Find > Find in All Tabs。如果窗口有多个标签页，你也可以从搜索栏下方的 Search 弹出式菜单中选取 All Tabs。
2. 键入要查找的内容。VectorPDF 会逐个搜索标签页，并在找到结果时立即显示。

所有标签页搜索完毕后，结果会按相关性排序。与搜索单个文稿时一样，结果按章节分组，最相关的章节排在最前面：

- 相对于章节长度，文本出现最密集的章节排在最前面。
- 在密集程度相近的章节中，如果包含该文本的其他章节引用了某个章节（例如“see 9.4.2.1”），该章节就会上移。这样，对某项内容作出规定的章节通常会排在仅仅提及它的章节之前。

章节内的结果仍按页面顺序排列。每个章节名称下方会显示它所在的标签页。没有大纲的文稿，其结果按页面分组。

无论 Search 在哪一侧，窗口的每个标签页都会显示相同的结果，因此切换标签页时结果保持不变。点按某个结果会将其标签页移到最前面并前往该结果。Return 和 ⌘G 前往列表中的下一个结果，⌥⌘G 前往下一章节，并在需要时切换标签页。要依次浏览最相关的章节，请从选项按钮中选取 Show Sections Only，然后按下 ⌥⌘G。每个标签页还会高亮显示自己的结果，并在其 Search 标签页中列出这些结果。

如果你向窗口添加标签页，或者某个标签页的文稿发生更改，VectorPDF 会重新搜索所有标签页。关闭标签页后，其结果会被移除。

扫描页面上已识别的文本也会被搜索。如果有些扫描页面尚未识别，Search 会显示略过了多少页；点按 Run OCR 可识别这些页面并重新搜索。如果某个标签页的文稿仍在打开，VectorPDF 会等待几秒钟，如果未能搜索该文稿则会告诉你。待其打开后，点按 Search Again。

首次搜索较长的文稿时，排序所需的时间会稍长一些，因为 VectorPDF 需要读取各章节之间的引用关系。之后的搜索会使用已读取的信息。

### 标准及其修正案 {#standards-and-their-amendments}

标准的修正案按其所更改的条款为更改内容编号，因此修正案中的 9.4.2.1 就是对标准中 9.4.2.1 的更改。要将它们放在一起查看，请点按搜索栏旁边的选项按钮，然后选取 Combine Sections with the Same Number。不同标签页中编号相同的章节随后会显示为一个章节，下方列出每个标签页的结果，并且一个标签页中的引用也会计入另一个标签页中的章节。

除非你将其打开，否则此选项处于关闭状态，因为在互不相关的文稿中，编号相同的章节并不是同一内容。窗口会记住此设置，从该窗口存储的[标签页组](favorites-and-tab-groups.md#tab-groups)也会记住。

### 恢复为搜索单个文稿

按下 ⌘F，或从 Search 弹出式菜单中选取 This Document。窗口中的每个标签页都会恢复为在各自的文稿中搜索相同的文本，结果按页面顺序排列。

## 再次搜索以前搜索过的内容

每个文稿会记住你前往过结果的最近 10 次搜索。要再次搜索其中一项：

- 点按搜索栏中的放大镜并选择它，或者
- 在搜索栏为空时，在搜索栏下方的 Recent Searches 列表中点按它。

VectorPDF 会前往最近的结果。要清除文稿的搜索记录，请从放大镜中选择 Clear Recent Searches，或点按列表上方的 Clear。对文稿应用涂黑也会清除其最近搜索。

## 搜索选项 {#search-options}

搜索栏下方的按钮用于更改文本的匹配方式。每个按钮在打开时会高亮显示：

- **Match Case：** 仅查找大小写相同的文本。
- **Whole Word：** 不匹配较长单词中的部分内容。
- **Smart** (Smart Search)： 除非你将其关闭，否则此选项处于打开状态。空格、连字符、破折号和换行符可以相互匹配，因此搜索“end-to-end”也会找到“end to end”，即使它跨越换行也是如此。直引号和弯引号也可以相互匹配。

如果找不到某些内容，请先检查以下设置：Match Case 和 Whole Word 在打开时会排除部分结果，关闭 Smart 也会如此。

要更改结果的列出方式，请点按搜索栏旁边的选项按钮：

- **Show Sections Only：** 隐藏每个章节的结果，只保留章节列表。请参阅[仅查看章节](#see-just-the-sections)。
- **Show Search on Right：** 将 Search 从边栏移到窗口右侧，以便你在[大纲旁边](#see-results-beside-the-outline)查看它。

## 忽略文本中的干扰内容 {#ignore-clutter-in-the-text}

有些文稿在句子中间放置标记（例如引文编号），导致无法找到短语。Smart Search 可以跳过这些标记。

1. 选取 VectorPDF > Settings，然后点按 Advanced。
2. 在 Ignored Search Patterns 旁边，点按 Edit。
3. 添加一个现成的模式或你自己的正则表达式，然后将其打开。

现成的模式涵盖 [12] 这样的数字引文、商标符号、*123 这样的星号页码以及 IEEE 802.11 注释标签。

## 扫描文稿

扫描页面在被识别之前没有可搜索的文本。请参阅[搜索和选择扫描页面上的文本](scanned-pages.md)。
