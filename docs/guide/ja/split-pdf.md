<!-- keywords: 分割, 分ける, 抽出, ページ, split, divide, separate, extract, pages, セクション, 章, アウトライン, sections, chapters, outline, PDF -->
<!-- source: efe969af1e32 -->

# PDF を分割する

1. File > Split PDF を選択します。
2. Split Method で、次のいずれかを選択します:
   - **Every N Pages:** 指定したページ数ごとに新しいファイルを作成します。
   - **Single Pages:** ページごとに 1 つのファイルを作成します。
   - **Page Ranges:** ページ番号または範囲をコンマで区切って入力します。例: `1-5, 6-12, 13-20`
   - **Sections:** [アウトライン](outline-and-thumbnails.md)の最上位の項目 (章など) ごとに 1 つのファイルを作成します。セクションの終わりと次のセクションの始まりが同じページにある場合、そのページは両方のファイルに入ります。最初のセクションより前のページは、Front Matter という別のファイルになります。
3. Save Location で Choose をクリックして、フォルダを選択します。
4. File Naming で、接頭辞を入力し、スタイルとして Part Number または Page Range を選択します。Sections で分割する場合は Section Title も選択できます。作成されるファイルは Output Preview に表示されます。
5. Split PDF をクリックします。

書類にアウトラインがない場合は、先に[見出しからアウトラインを作成](outline-and-thumbnails.md#build-an-outline-from-headings)してから、Sections で分割できます。

元の書類は変更されません。分割が完了したら、Reveal in Finder をクリックするとファイルを確認できます。新しい PDF には、ページの注釈、フォームフィールド、レイヤーが引き継がれます。
