<!-- keywords: tarjar, tarja, tarjamento, ocultar, censurar, remover, confidencial, CPF, cartão de crédito, e-mail, telefone, data, localizar e tarjar, metadados, marcadores, anexos, redact, redaction, redactions, remove, black out, sensitive, SSN, credit card, email, phone, date, find and redact, metadata, bookmarks, attachments, PDF -->
<!-- source: 8691ebfa50dc -->

# Tarjar conteúdo confidencial

O tarjamento remove conteúdo de um PDF permanentemente. O VectorPDF apaga do arquivo o texto, os pixels de imagem e os traços que estão sob a área tarjada, junto com as anotações e os campos de formulário que a tocam. Ele não apenas os cobre com uma caixa, e as revisões anteriores não são mantidas quando você salva. Se um campo de formulário aparece em vários lugares, tarjar um deles apaga o valor do campo em todos.

Na primeira vez que você tarja algo em um documento, um alerta explica o que mais muda:

- **Removido do documento inteiro:** metadados como título e autor, anexos, miniaturas de página, texto alternativo para acessibilidade e dados de formulário XFA. Para mantê-los, tarje uma cópia.
- **Os marcadores são mantidos,** e cada palavra tarjada nos títulos deles é substituída por [Redacted]. O texto em imagens e digitalizações não pode ser comparado, portanto verifique os marcadores você mesmo depois de tarjá-los.
- **Não removido:** tudo o que foi [recortado](crop-pages.md) de uma página, exceto os resultados que você tarjar, destinos nomeados, rótulos de página, nomes de camadas e JavaScript. Eles ainda podem conter o texto.

> **Aviso:** O tarjamento entra em vigor assim que você o aplica, e não há como desfazê-lo com Undo. O arquivo original só é alterado quando você salva, portanto, para recomeçar, feche o documento sem salvar. Guarde uma cópia do original e use Save As para salvar a versão tarjada com um novo nome. As alterações feitas antes do tarjamento também não podem mais ser desfeitas.

Pressione ⌥⌘R ou escolha View > Show Redact Toolbar.

## Tarjar uma área

1. Escolha **Redact Region**.
2. Escolha Black ou White como cor da tarja.
3. Arraste sobre a área que deseja tarjar.

## Localizar e tarjar

1. Escolha **Find & Redact**.
2. Escolha o que procurar:
   - **Text / Phrase**, com as opções Match Case e Whole Word.
   - **Custom Regular Expression**, como `[A-Z]{3}-\d{5}`.
   - **Social Security Number (SSN)**, **Credit Card Number**, **Email Address**, **Phone Number** ou **Date**. Essas opções encontram automaticamente formatos comuns.
3. Clique em Find.
4. Verifique as correspondências. Clique em uma para vê-la na página e desmarque as que deseja manter.
5. Escolha uma ação:
   - **Redact** remove o conteúdo e deixa uma caixa preta ou branca.
   - **Remove** remove o conteúdo e não deixa nenhuma caixa.
6. Clique em **Redact Selected** ou **Remove Selected**.

> **Aviso:** A detecção automática pode deixar passar alguns itens, principalmente formatos incomuns ou texto em imagens. Verifique o documento antes de compartilhá-lo. O texto em páginas digitalizadas precisa ser tarjado com Redact Region.

> **Importante:** Find & Redact também encontra o texto recortado das páginas, marcado como “Off page” na lista. Ele não encontra texto nas partes ocultas das imagens, e **Redact Region** só alcança o que está visível. Para verificar o que foi recortado, mostre as páginas inteiras: escolha Edit > Crop Pages, clique em **Whole Page**, escolha All pages e clique em Show Whole Pages.

Se você recortar, girar, mover, adicionar ou apagar páginas, a lista de resultados é limpa. Clique em Find novamente.

## Salvar o resultado

Pressione ⇧⌘S para salvar o documento tarjado com um novo nome. Salvar também apaga o índice de busca do [Agent](agent.md) para o documento, que poderia conter o texto removido.
