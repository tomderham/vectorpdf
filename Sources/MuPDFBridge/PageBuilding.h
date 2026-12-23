//
// VectorPDF
// Copyright (c) 2026 Thomas Derham
//
// This program is free software: you can redistribute it and/or modify it
// under the terms of the GNU Affero General Public License as published by
// the Free Software Foundation, either version 3 of the License, or (at your
// option) any later version.
//
// This application links to and incorporates the MuPDF framework, which is
// Copyright (c) 2006-2026 Artifex Software, Inc.
//
// VECTORPDF IS PROVIDED "AS IS" WITHOUT ANY WARRANTY, AND ALL
// WARRANTIES, WHETHER EXPRESSED OR IMPLIED, INCLUDING WARRANTY OF
// MERCHANTABILITY OR FITNESS FOR A PARTICULAR PURPOSE, ARE DISCLAIMED.
//

#ifndef VP_PAGE_BUILDING_H
#define VP_PAGE_BUILDING_H

#include "include/MuPDFBridge.h"

// Copies more than the pages from src to dst, with the map their contents were copied with.
typedef void (vp_copy_extras_fn)(fz_context *ctx, pdf_document *dst, pdf_document *src, pdf_graft_map *map);

// Lists src's layers in dst, hidden where src hides them.
vp_copy_extras_fn vp_copy_layers;

// Inserts copies of src_pages of src (which may be dst itself) into dst at insert_slot, with
// their annotations and the page entries pdf_graft_page leaves out (MuPDFBridge.c). extras,
// which may be NULL, runs once the pages' contents are copied.
void vp_copy_pages(fz_context *ctx, pdf_document *dst, pdf_document *src, const int *src_pages, int count, int insert_slot, vp_copy_extras_fn *extras);

#endif
