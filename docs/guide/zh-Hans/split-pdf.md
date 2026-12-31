<!-- keywords: 拆分, 分割, 分离, 提取, 页面, split, divide, separate, extract, pages, 章节, 大纲, sections, chapters, outline, PDF -->
<!-- source: efe969af1e32 -->

# 拆分 PDF

1. 选取 File > Split PDF。
2. 在 Split Method 下，选取以下方式之一：
   - **Every N Pages：** 每隔指定页数生成一个新文件。
   - **Single Pages：** 每页一个文件。
   - **Page Ranges：** 输入以逗号分隔的页码或页面范围，例如 `1-5, 6-12, 13-20`。
   - **Sections：** 为[大纲](outline-and-thumbnails.md)中的每个顶层条目（例如每一章）生成一个文件。如果一节的结尾和下一节的开头在同一页，该页会同时放入两个文件。第一节之前的页面会放入名为 Front Matter 的单独文件。
3. 在 Save Location 下，点按 Choose 以选取文件夹。
4. 在 File Naming 下，输入前缀并选取样式：Part Number 或 Page Range；按 Sections 拆分时还可以选取 Section Title。Output Preview 会显示将要创建的文件。
5. 点按 Split PDF。

如果文稿没有大纲，可以先[根据标题生成大纲](outline-and-thumbnails.md#build-an-outline-from-headings)，然后按 Sections 拆分。

原始文稿不会更改。拆分完成后，点按 Reveal in Finder 可查看这些文件。新的 PDF 会保留页面的批注、表单域和图层。
