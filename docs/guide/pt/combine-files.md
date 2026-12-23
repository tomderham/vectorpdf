<!-- keywords: combinar, mesclar, juntar, unir, vários arquivos, um só PDF, imagens em PDF, fotos, converter, criar PDF, combine, merge, join, append, several files, one PDF, images to PDF, pictures, photos, JPEG, PNG, HEIC, TIFF, convert, create PDF, bind -->
<!-- source: a4db8125f1cb -->

# Combinar arquivos em um só PDF

Você pode criar um PDF a partir de vários PDFs e imagens, ou transformar uma única imagem em PDF. Os arquivos que você combina não são alterados.

1. Escolha File > Combine Files into PDF. Não é preciso ter nenhum documento aberto.
2. Arraste PDFs e imagens para a lista ou clique em Add Files.
3. Arraste os arquivos para a ordem que você quer. Para mover ou remover arquivos, você também pode clicar neles com o botão direito.
4. Se um PDF estiver bloqueado, clique em Enter Password. O PDF combinado não terá senha. Para adicionar uma, consulte [Senhas e criptografia](passwords.md).
5. Clique em Combine e escolha onde salvar. O novo PDF é aberto quando está pronto.

Para adicionar páginas a um documento que já está aberto, use [Insert Pages from PDF](pages.md#other-page-commands).

## Imagens

Você pode adicionar imagens JPEG, PNG, HEIC, TIFF e da maioria dos outros formatos. Cada uma vira uma página, e um TIFF com várias páginas vira várias.

Em **Page size for pictures**, escolha:

- **A4 ou US Letter:** a imagem é centralizada e fica tão grande quanto couber, e a página é girada para se adequar a ela. Imagens pequenas não são ampliadas.
- **Same as Picture:** a página tem o tamanho da imagem.

As imagens JPEG entram como estão, sem perda de qualidade. Se as suas imagens forem digitalizações, o VectorPDF pode [reconhecer o texto delas](scanned-pages.md) depois que o PDF estiver aberto.

## O sumário

**Add each file's name to the outline** dá a cada arquivo uma entrada no [sumário](outline-and-thumbnails.md), com o sumário do próprio arquivo abaixo dela. Desative essa opção para manter apenas os sumários dos arquivos, um após o outro.

## O que é mantido

Links, comentários, marcações, campos de formulário e camadas vêm com cada PDF. Se dois formulários tiverem um campo com o mesmo nome, um deles é renomeado para que cada um mantenha seu próprio valor.

Estes itens não são mantidos:

- **Assinaturas digitais:** uma assinatura cobre apenas o arquivo em que foi feita, portanto não é válida no arquivo combinado.
- **Rótulos de página:** como i, ii, iii. As páginas são numeradas a partir de 1.
- **Arquivos anexados,** a menos que estejam anexados a uma página.
- **Alterações não salvas** em um documento aberto. Salve-o antes.
