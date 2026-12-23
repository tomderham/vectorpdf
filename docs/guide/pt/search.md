<!-- keywords: buscar, busca, localizar, localizar próximo, maiúsculas e minúsculas, palavra inteira, busca inteligente, padrões ignorados, expressão regular, etiquetas, pesquisas recentes, histórico de pesquisa, seção, sumário, índice, lado direito, ao lado do sumário, mover a busca, todas as abas, cada aba, outras abas, próxima seção, seção anterior, somente seções, recolher, ocultar resultados, buscar em todas as abas, relevância, mais relevantes, combinar seções, mesmo número, resultados ausentes, nenhum resultado, caminho da seção, hierarquia, mostrar no sumário, emenda, norma, search, find, find next, match case, whole word, smart search, ignored patterns, regular expression, regex, tags, recent searches, search history, section, outline, table of contents, right side, beside the outline, move search, all tabs, every tab, other tabs, next section, previous section, sections only, collapse, hide results, find in all tabs, relevance, ranked, most relevant, combine sections, same number, missing results, no results, section path, breadcrumb, hierarchy, show in outline, amendment, standard, PDF -->
<!-- source: 11b488d9dd54 -->

# Buscar em um documento

## Encontrar texto

1. Pressione ⌘F. O VectorPDF mostra a aba Search na barra lateral, ou à direita da janela se você a [moveu para lá](#see-results-beside-the-outline).
2. Digite o que você procura. Os resultados aparecem à medida que são encontrados, a partir da página em que você está.

Os resultados são listados por página, cada um com o texto ao redor, e todas as correspondências ficam realçadas no documento. Em um documento com [sumário](outline-and-thumbnails.md), os resultados também são agrupados pela seção em que estão. O nome da seção fica no topo da lista enquanto você rola pelos resultados dela. Para ver [de quais seções maiores ela faz parte](#see-where-a-section-is), mantenha o ponteiro sobre o nome ou clique nele com o botão direito.

## Navegar entre os resultados

| Para | Faça o seguinte |
| --- | --- |
| Ir para o próximo resultado | Pressione Return ou ⌘G, ou clique na seta para baixo |
| Ir para o resultado anterior | Pressione ⇧Return ou ⇧⌘G, ou clique na seta para cima |
| Ir para qualquer resultado | Clique nele |
| Percorrer a lista | Clique em um resultado e pressione as teclas de seta |
| Ir para o primeiro resultado da próxima seção | Pressione ⌥⌘G ou ⌥Return, ou ⌥ com uma tecla de seta na lista |
| Ir para o primeiro resultado da seção anterior | Pressione ⇧⌥⌘G ou ⇧⌥Return |
| Ir para o primeiro resultado de uma seção | Clique no nome da seção |

Clique em um resultado com o botão direito para [criar uma âncora](anchors.md) a partir dele ou abri-lo em uma nova janela.

### Ver onde uma seção está {#see-where-a-section-is}

Clique com o botão direito no nome de uma seção nos resultados para ver onde ela está no sumário: as seções de que ela faz parte, de cima para baixo, e depois a própria seção. Escolha uma para ir ao título dela. O menu também tem:

- **Show in Outline:** abre o sumário na barra lateral e seleciona a seção, sem mover a página.
- **Copy Section Path:** copia os nomes de todos os níveis.
- **Hide Results** ou **Show Results:** fecha ou abre os resultados da seção na lista.

Você também pode manter o ponteiro sobre o nome para ver o mesmo caminho. Quando seções de várias abas estão [combinadas](#standards-and-their-amendments), o menu mostra o caminho de cada aba.

### Ver somente as seções {#see-just-the-sections}

Quando uma busca encontra muitos resultados, pode ser mais fácil navegar entre as seções que os contêm. Clique no triângulo ao lado do nome de uma seção para ocultar ou mostrar os resultados dela; o número ao lado do nome indica quantos são. Para ocultar os resultados de todas as seções, clique no botão de opções ao lado do campo de busca e escolha Show Sections Only, depois abra as seções que quiser. A seção com o resultado atual fica realçada enquanto os resultados dela estão ocultos.

## Ver os resultados ao lado do sumário {#see-results-beside-the-outline}

Para ver os resultados e o sumário ao mesmo tempo, clique no botão de opções ao lado do campo de busca e escolha Show Search on Right. A busca passa para o lado direito da janela e a barra lateral mostra o sumário, ou as miniaturas das páginas se o documento não tiver sumário. Cada item do sumário com resultados mostra quantos tem, e a contagem da seção com o resultado atual fica realçada. Uma seção com as subseções ocultas também conta os resultados dentro delas. Clique em um item do sumário e a lista de resultados rola até os resultados dessa seção (ou os das subseções, se ela não tiver nenhum próprio), enquanto a página mostra o título da seção; o resultado atual continua o mesmo até você clicar em um.

Todas as abas de uma janela mantêm a busca do mesmo lado: mova-a em uma aba e ela se move nas outras. Uma nova janela coloca a busca onde você a moveu pela última vez, e um [Grupo de Abas](favorites-and-tab-groups.md#tab-groups) lembra o lado da janela dele. Para devolvê-la à barra lateral, escolha Show Search on Right novamente para desativá-la. Para ocultá-la enquanto estiver à direita, clique no botão de fechar (×) ao lado dela. Para mostrá-la de novo, pressione ⌘F ou clique no botão Search no topo da barra lateral.

A busca divide o lado direito com o [Inspector](rulers-and-inspector.md#the-inspector). Quando os dois estão abertos, alterne entre eles com os botões Search e Inspector no topo.

## Buscar em todas as abas de uma janela {#search-all-the-tabs-in-a-window}

Para buscar em todos os documentos abertos como abas na janela:

1. Pressione ⇧⌘F ou escolha Edit > Find > Find in All Tabs. Se a janela tiver mais de uma aba, você também pode escolher All Tabs no menu pop-up Search, abaixo do campo de busca.
2. Digite o que você procura. O VectorPDF busca nas abas uma após a outra e mostra os resultados à medida que os encontra.

Depois da busca em todas as abas, os resultados são colocados em ordem de relevância. Eles são agrupados por seção, como em um único documento, com as seções mais relevantes primeiro:

- As seções em que o texto aparece com mais densidade, em relação ao tamanho delas, vêm primeiro.
- Entre seções com densidade parecida, uma seção sobe quando outras seções que contêm o texto fazem referência a ela, por exemplo com “see 9.4.2.1”. Isso costuma colocar a seção que especifica algo à frente das que apenas o mencionam.

Dentro de uma seção, os resultados seguem a ordem das páginas. Abaixo do nome de cada seção aparece a aba em que ela está. Em um documento sem sumário, os resultados são agrupados por página.

A busca mostra os mesmos resultados em todas as abas da janela, onde quer que ela esteja, então eles permanecem quando você alterna entre abas. Clique em um resultado para trazer a aba dele para a frente e ir até ele. Return e ⌘G vão para o próximo resultado da lista, e ⌥⌘G para a próxima seção, trocando de aba quando necessário. Para percorrer as seções mais relevantes uma a uma, escolha Show Sections Only no botão de opções e pressione ⌥⌘G. Cada aba também realça seus próprios resultados, e a aba Search dela os lista.

Se você adicionar uma aba à janela, ou se o documento de uma aba mudar, o VectorPDF busca novamente em todas as abas. Quando você fecha uma aba, os resultados dela são removidos.

O texto reconhecido em páginas digitalizadas também é incluído na busca. Digitalizações e imagens que ainda não foram reconhecidas são reconhecidas em segundo plano depois da busca, e suas ocorrências são adicionadas aos resultados à medida que são encontradas. Se o documento de uma aba ainda estiver abrindo, o VectorPDF espera alguns segundos por ele e depois avisa se a busca não o incluiu. Clique em Search Again quando ele estiver aberto.

A primeira busca em um documento longo demora um pouco mais para ser ordenada, enquanto o VectorPDF lê como as seções se referem umas às outras. As buscas seguintes usam o que ele já leu.

### Normas e suas emendas {#standards-and-their-amendments}

As emendas de uma norma numeram as alterações de acordo com as cláusulas que alteram, então 9.4.2.1 em uma emenda é uma alteração em 9.4.2.1 da norma. Para vê-las juntas, clique no botão de opções ao lado do campo de busca e escolha Combine Sections with the Same Number. As seções com o mesmo número em abas diferentes passam a aparecer como uma só, com os resultados de cada aba abaixo, e as referências em uma aba contam para as seções de outra.

Essa opção fica desativada, a menos que você a ative, já que seções com o mesmo número em documentos sem relação entre si não são a mesma coisa. A janela se lembra dela, assim como um [Grupo de Abas](favorites-and-tab-groups.md#tab-groups) salvo a partir da janela.

### Voltar a buscar em um só documento

Pressione ⌘F ou escolha This Document no menu pop-up Search. Todas as abas da janela voltam a buscar o mesmo texto no próprio documento, com os resultados na ordem das páginas.

## Pesquisar novamente algo que já pesquisou

Cada documento lembra as últimas 10 pesquisas em que foi para um resultado. Para pesquisar uma delas novamente:

- Clique na lupa do campo de pesquisa e escolha-a, ou
- Com o campo de pesquisa vazio, clique nela na lista Recent Searches, abaixo do campo.

O VectorPDF vai para o resultado mais próximo. Para esquecer as pesquisas de um documento, escolha Clear Recent Searches na lupa ou clique em Clear acima da lista. Aplicar tarjas a um documento também apaga as pesquisas recentes dele.

## Opções de busca {#search-options}

Os botões abaixo do campo de busca mudam a forma como o texto é comparado. Cada um fica realçado enquanto está ativado:

- **Match Case:** encontra somente texto com as mesmas maiúsculas e minúsculas.
- **Whole Word:** não encontra correspondências dentro de palavras maiores.
- **Smart** (Smart Search): fica ativado, a menos que você o desative. Espaços, hifens, travessões e quebras de linha são tratados como equivalentes, de modo que “end-to-end” também encontra “end to end”, mesmo em uma quebra de linha. Aspas retas e curvas também são tratadas como equivalentes.

Se você não encontrar algo, verifique isto primeiro: Match Case e Whole Word deixam resultados de fora enquanto estão ativados, e desativar Smart também.

Para mudar a forma como os resultados são listados, clique no botão de opções ao lado do campo de busca:

- **Show Sections Only:** oculta os resultados de cada seção, deixando a lista de seções. Consulte [Ver somente as seções](#see-just-the-sections).
- **Show Search on Right:** move a busca da barra lateral para a direita da janela, para que você possa vê-la [ao lado do sumário](#see-results-beside-the-outline).

## Ignorar elementos que atrapalham o texto {#ignore-clutter-in-the-text}

Alguns documentos colocam marcadores no meio das frases, como números de citação, o que impede que uma expressão seja encontrada. O Smart Search pode ignorá-los.

1. Escolha VectorPDF > Settings e clique em Advanced.
2. Ao lado de Ignored Search Patterns, clique em Edit.
3. Adicione um dos padrões prontos ou sua própria expressão regular e ative-o.

Os padrões prontos abrangem citações numéricas como [12], símbolos de marca registrada, paginação com asterisco como *123 e etiquetas de comentários do IEEE 802.11.

## Documentos digitalizados

Páginas digitalizadas não têm texto para buscar até serem reconhecidas. Consulte [Buscar e selecionar texto em páginas digitalizadas](scanned-pages.md).
