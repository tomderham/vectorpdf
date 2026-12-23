<!-- keywords: 결합, 병합, 합치기, 이어 붙이기, 여러 파일, 하나의 PDF, 이미지를 PDF로, 사진, 변환, PDF 생성, combine, merge, join, append, several files, one PDF, images to PDF, pictures, photos, JPEG, PNG, HEIC, TIFF, convert, create PDF, bind -->
<!-- source: a4db8125f1cb -->

# 여러 파일을 하나의 PDF로 결합하기

여러 PDF와 이미지로 하나의 PDF를 만들거나 이미지 하나를 PDF로 변환할 수 있습니다. 결합하는 파일 자체는 변경되지 않습니다.

1. File > Combine Files into PDF를 선택합니다. 문서가 열려 있지 않아도 됩니다.
2. PDF와 이미지를 목록으로 드래그하거나 Add Files를 클릭합니다.
3. 파일을 원하는 순서로 드래그합니다. 파일을 오른쪽 클릭하여 이동하거나 제거할 수도 있습니다.
4. PDF가 잠겨 있으면 Enter Password를 클릭합니다. 결합된 PDF에는 암호가 없습니다. 암호를 추가하려면 [암호 및 암호화](passwords.md)를 참조하십시오.
5. Combine을 클릭한 다음 저장할 위치를 선택합니다. 준비가 되면 새 PDF가 열립니다.

이미 열려 있는 문서에 페이지를 추가하려면 [Insert Pages from PDF](pages.md#other-page-commands)를 사용하십시오.

## 이미지

JPEG, PNG, HEIC, TIFF 및 대부분의 다른 이미지 형식을 추가할 수 있습니다. 이미지마다 한 페이지가 되고, 여러 페이지로 된 TIFF는 여러 페이지가 됩니다.

**Page size for pictures**에서 다음 중 하나를 선택합니다.

- **A4 또는 US Letter:** 이미지가 가운데에 최대한 크게 배치되고, 페이지 방향은 이미지에 맞춰집니다. 작은 이미지는 확대되지 않습니다.
- **Same as Picture:** 페이지가 이미지와 같은 크기가 됩니다.

JPEG 이미지는 화질 손실 없이 그대로 들어갑니다. 이미지가 스캔인 경우 PDF가 열린 후 VectorPDF에서 [텍스트를 인식](scanned-pages.md)할 수 있습니다.

## 개요

**Add each file's name to the outline**을 켜면 각 파일이 [개요](outline-and-thumbnails.md)에 항목으로 추가되고, 그 아래에 파일 자체의 개요가 들어갑니다. 끄면 각 파일의 개요만 차례로 이어집니다.

## 유지되는 항목

링크, 주석, 마크업, 양식 필드, 레이어는 각 PDF에서 함께 가져옵니다. 두 양식에 이름이 같은 필드가 있으면 각각의 값을 유지할 수 있도록 하나의 이름이 변경됩니다.

다음 항목은 유지되지 않습니다.

- **디지털 서명:** 서명은 서명이 이루어진 파일에만 적용되므로 결합된 파일에서는 유효하지 않습니다.
- **페이지 레이블:** i, ii, iii 등. 페이지 번호는 1부터 매겨집니다.
- **첨부 파일:** 단, 페이지에 첨부된 파일은 유지됩니다.
- **저장하지 않은 변경 사항:** 열려 있는 문서의 변경 사항은 먼저 저장하십시오.
