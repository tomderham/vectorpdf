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

// Pages made and measured: how much of a page is a picture whose text can't be read, cropping,
// pages made from pictures, and putting several documents into one.

#include "MuPDFBridge.h"
#include "PageBuilding.h"
#include "TextClipFilter.h"
#include <math.h>
#include <string.h>

// MARK: - Pictures of text

// Cells across and down the page in which pictures and text are looked for.
#define SCAN_GRID 40

static int grid_cell(float value, float start, float size) {
    int cell = (int)floorf((value - start) / size * SCAN_GRID);
    return cell < 0 ? 0 : cell >= SCAN_GRID ? SCAN_GRID - 1 : cell;
}

void mupdf_stext_scan_summary(fz_stext_page *stext, fz_rect bounds, mupdf_scan_summary *out) {
    memset(out, 0, sizeof *out);
    float width = bounds.x1 - bounds.x0, height = bounds.y1 - bounds.y0;
    if (!stext || width <= 0 || height <= 0) return;
    unsigned char image[SCAN_GRID][SCAN_GRID] = {{0}}, text[SCAN_GRID][SCAN_GRID] = {{0}};
    int has_image = 0;
    for (fz_stext_block *block = stext->first_block; block; block = block->next) {
        if (block->type != FZ_STEXT_BLOCK_IMAGE) continue;
        fz_rect r = fz_intersect_rect(block->bbox, bounds);
        if (fz_is_empty_rect(r)) continue;
        has_image = 1;
        // The cells whose centre is in the picture.
        for (int y = 0; y < SCAN_GRID; y++) {
            float cy = bounds.y0 + (y + 0.5f) * height / SCAN_GRID;
            if (cy < r.y0 || cy > r.y1) continue;
            for (int x = 0; x < SCAN_GRID; x++) {
                float cx = bounds.x0 + (x + 0.5f) * width / SCAN_GRID;
                if (cx >= r.x0 && cx <= r.x1) image[y][x] = 1;
            }
        }
    }
    for (fz_stext_block *block = stext->first_block; block; block = block->next) {
        if (block->type != FZ_STEXT_BLOCK_TEXT) continue;
        for (fz_stext_line *line = block->u.t.first_line; line; line = line->next) {
            for (fz_stext_char *ch = line->first_char; ch; ch = ch->next) {
                if (ch->c <= 32 || ch->c == 0xA0) continue;
                out->text_chars++;
                if (!has_image) continue;
                fz_rect r = fz_rect_from_quad(ch->quad);
                int x0 = grid_cell(r.x0, bounds.x0, width), x1 = grid_cell(r.x1, bounds.x0, width);
                int y0 = grid_cell(r.y0, bounds.y0, height), y1 = grid_cell(r.y1, bounds.y0, height);
                int over = image[grid_cell((r.y0 + r.y1) / 2, bounds.y0, height)][grid_cell((r.x0 + r.x1) / 2, bounds.x0, width)];
                if (over) {
                    out->image_chars++;
                    // Neither filled nor stroked: the invisible text recognition adds.
                    if (!(ch->flags & (FZ_STEXT_FILLED | FZ_STEXT_STROKED))) out->hidden_image_chars++;
                }
                for (int y = y0; y <= y1; y++)
                    for (int x = x0; x <= x1; x++) text[y][x] = 1;
            }
        }
    }
    int images = 0, unread = 0;
    for (int y = 0; y < SCAN_GRID; y++)
        for (int x = 0; x < SCAN_GRID; x++) {
            images += image[y][x];
            unread += image[y][x] && !text[y][x];
        }
    out->image_fraction = (float)images / (SCAN_GRID * SCAN_GRID);
    out->unread_fraction = (float)unread / (SCAN_GRID * SCAN_GRID);
}

// MARK: - Cropping

static pdf_document *require_pdf(fz_context *ctx, fz_document *doc) {
    pdf_document *pdoc = pdf_document_from_fz_document(ctx, doc);
    if (!pdoc) fz_throw(ctx, FZ_ERROR_ARGUMENT, "Document is not a PDF");
    return pdoc;
}

static int failed(fz_context *ctx, const char **out_error) {
    if (out_error) *out_error = fz_caught_message(ctx);
    return fz_caught(ctx) ? fz_caught(ctx) : -1;
}

int mupdf_page_uncropped_bounds(fz_context *ctx, fz_document *doc, int pageno, fz_rect *out, const char **out_error) {
    if (!ctx || !doc || !out) return -1;
    pdf_page *page = NULL;
    fz_var(page);
    fz_try(ctx) {
        page = pdf_load_page(ctx, require_pdf(ctx, doc), pageno);
        fz_matrix ctm, unused;
        fz_rect media;
        pdf_page_transform(ctx, page, NULL, &ctm);
        pdf_page_obj_transform_box(ctx, page->obj, &media, &unused, FZ_MEDIA_BOX);
        *out = fz_transform_rect(media, ctm);
    } fz_always(ctx) {
        if (page) fz_drop_page(ctx, (fz_page *)page);
    } fz_catch(ctx) {
        return failed(ctx, out_error);
    }
    return 0;
}

int mupdf_stext_page_load_uncropped(fz_context *ctx, fz_document *doc, int pageno, fz_stext_page **out_stext, const char **out_error) {
    if (!ctx || !doc || !out_stext) return -1;
    *out_stext = NULL;
    pdf_page *page = NULL;
    fz_var(page);
    fz_try(ctx) {
        page = pdf_load_page(ctx, require_pdf(ctx, doc), pageno);
        fz_stext_options opts;
        memset(&opts, 0, sizeof opts);
        // As mupdf_stext_page_load.
        opts.flags = FZ_STEXT_PRESERVE_WHITESPACE | FZ_STEXT_PRESERVE_IMAGES | FZ_STEXT_COLLECT_VECTORS | FZ_STEXT_LAZY_VECTORS;
        *out_stext = vp_new_stext_page_uncropped(ctx, page, &opts);
    } fz_always(ctx) {
        if (page) fz_drop_page(ctx, (fz_page *)page);
    } fz_catch(ctx) {
        return failed(ctx, out_error);
    }
    return 0;
}

int mupdf_render_uncropped_page(fz_context *ctx, fz_document *doc, int pageno, float scale, fz_pixmap **out_pixmap, const char **out_error) {
    if (!ctx || !doc || !out_pixmap) return -1;
    *out_pixmap = NULL;
    pdf_page *page = NULL;
    pdf_obj *own = NULL, *whole = NULL;
    fz_var(page); fz_var(own); fz_var(whole);
    fz_try(ctx) {
        page = pdf_load_page(ctx, require_pdf(ctx, doc), pageno);
        fz_rect media;
        fz_matrix unused;
        pdf_page_obj_transform_box(ctx, page->obj, &media, &unused, FZ_MEDIA_BOX);
        // Drawing is clipped to the CropBox, so it's drawn from a copy of the page's dictionary
        // without one: changing the page's own would count as an edit of the document.
        whole = pdf_copy_dict(ctx, page->obj);
        pdf_dict_put_rect(ctx, whole, PDF_NAME(CropBox), media);
        own = page->obj;
        page->obj = whole;
        *out_pixmap = fz_new_pixmap_from_page(ctx, (fz_page *)page, fz_scale(scale, scale), fz_device_rgb(ctx), 0);
    } fz_always(ctx) {
        if (own) page->obj = own;
        pdf_drop_obj(ctx, whole);
        if (page) fz_drop_page(ctx, (fz_page *)page);
    } fz_catch(ctx) {
        return failed(ctx, out_error);
    }
    return 0;
}

int mupdf_pdf_page_is_cropped(fz_context *ctx, fz_document *doc, int pageno) {
    if (!ctx || !doc) return 0;
    int cropped = 0;
    fz_try(ctx) {
        pdf_document *pdoc = pdf_document_from_fz_document(ctx, doc);
        if (pdoc) {
            pdf_obj *page = pdf_lookup_page_obj(ctx, pdoc, pageno);
            pdf_obj *crop = pdf_dict_get_inheritable(ctx, page, PDF_NAME(CropBox));
            if (crop) {
                // As when the page is drawn, which clips to the box whatever it is.
                fz_rect media = pdf_to_rect(ctx, pdf_dict_get_inheritable(ctx, page, PDF_NAME(MediaBox)));
                fz_rect box = pdf_to_rect(ctx, crop);
                cropped = box.x0 > media.x0 || box.y0 > media.y0 || box.x1 < media.x1 || box.y1 < media.y1;
            }
        }
    } fz_catch(ctx) {
        fz_report_error(ctx);
        cropped = 1;
    }
    return cropped;
}

int mupdf_pdf_crop_page(fz_context *ctx, fz_document *doc, int pageno, const fz_rect *crop, const char **out_error) {
    if (!ctx || !doc) return -1;
    pdf_page *page = NULL;
    fz_var(page);
    fz_try(ctx) {
        page = pdf_load_page(ctx, require_pdf(ctx, doc), pageno);
        fz_matrix ctm, unused;
        fz_rect media;
        pdf_page_transform(ctx, page, NULL, &ctm);
        pdf_page_obj_transform_box(ctx, page->obj, &media, &unused, FZ_MEDIA_BOX);
        fz_rect box = media;
        if (crop) {
            box = fz_intersect_rect(fz_transform_rect(*crop, fz_invert_matrix(ctm)), media);
            // In points as shown: a page with a large UserUnit can be a few of its units across.
            fz_rect left = fz_transform_rect(box, ctm);
            if (fz_is_empty_rect(box) || left.x1 - left.x0 < 3 || left.y1 - left.y0 < 3)
                fz_throw(ctx, FZ_ERROR_ARGUMENT, "The crop leaves nothing of page %d", pageno + 1);
        }
        pdf_dict_del(ctx, page->obj, PDF_NAME(CropBox));
        // Put on the page unless it's the whole page anyway: one from the page tree still applies.
        if (crop || pdf_dict_get_inheritable(ctx, page->obj, PDF_NAME(CropBox)))
            pdf_dict_put_rect(ctx, page->obj, PDF_NAME(CropBox), box);
    } fz_always(ctx) {
        if (page) fz_drop_page(ctx, (fz_page *)page);
    } fz_catch(ctx) {
        return failed(ctx, out_error);
    }
    return 0;
}

// MARK: - Building documents

int mupdf_pdf_create(fz_context *ctx, fz_document **out_doc, const char **out_error) {
    if (!ctx || !out_doc) return -1;
    *out_doc = NULL;
    fz_try(ctx) {
        *out_doc = (fz_document *)pdf_create_document(ctx);
    } fz_catch(ctx) {
        return failed(ctx, out_error);
    }
    return 0;
}

int mupdf_pdf_append_image_page(fz_context *ctx, fz_document *doc, const unsigned char *data, size_t length,
                                float page_width, float page_height, fz_matrix placement, const char **out_error) {
    if (!ctx || !doc || !data || length == 0) return -1;
    fz_buffer *buffer = NULL, *contents = NULL;
    fz_image *image = NULL;
    pdf_obj *image_ref = NULL, *resources = NULL, *page = NULL;
    fz_var(buffer); fz_var(contents); fz_var(image);
    fz_var(image_ref); fz_var(resources); fz_var(page);
    fz_try(ctx) {
        pdf_document *pdoc = require_pdf(ctx, doc);
        buffer = fz_new_buffer_from_copied_data(ctx, data, length);
        image = fz_new_image_from_buffer(ctx, buffer);
        image_ref = pdf_add_image(ctx, pdoc, image);
        resources = pdf_new_dict(ctx, pdoc, 1);
        pdf_obj *xobjects = pdf_dict_put_dict(ctx, resources, PDF_NAME(XObject), 1);
        pdf_dict_puts(ctx, xobjects, "Im0", image_ref);
        contents = fz_new_buffer(ctx, 128);
        fz_append_printf(ctx, contents, "q %g %g %g %g %g %g cm /Im0 Do Q\n",
            placement.a, placement.b, placement.c, placement.d, placement.e, placement.f);
        page = pdf_add_page(ctx, pdoc, fz_make_rect(0, 0, page_width, page_height), 0, resources, contents);
        pdf_insert_page(ctx, pdoc, -1, page);
    } fz_always(ctx) {
        fz_drop_buffer(ctx, buffer);
        fz_drop_buffer(ctx, contents);
        fz_drop_image(ctx, image);
        pdf_drop_obj(ctx, image_ref);
        pdf_drop_obj(ctx, resources);
        pdf_drop_obj(ctx, page);
    } fz_catch(ctx) {
        return failed(ctx, out_error);
    }
    return 0;
}

/* Lists the source's layers in the target, hidden where the source hides them: a layer that
   isn't listed is always shown, so what the source hides would appear. */
void vp_copy_layers(fz_context *ctx, pdf_document *dst, pdf_document *src, pdf_graft_map *map) {
    pdf_obj *from = pdf_dict_getp(ctx, pdf_trailer(ctx, src), "Root/OCProperties");
    pdf_obj *from_layers = pdf_dict_get(ctx, from, PDF_NAME(OCGs));
    int count = pdf_array_len(ctx, from_layers);
    if (count == 0) return;
    pdf_obj *root = pdf_dict_get(ctx, pdf_trailer(ctx, dst), PDF_NAME(Root));
    pdf_obj *to = pdf_dict_get(ctx, root, PDF_NAME(OCProperties));
    if (!to) to = pdf_dict_put_dict(ctx, root, PDF_NAME(OCProperties), 2);
    pdf_obj *to_layers = pdf_dict_get(ctx, to, PDF_NAME(OCGs));
    if (!to_layers) to_layers = pdf_dict_put_array(ctx, to, PDF_NAME(OCGs), count);
    pdf_obj *config = pdf_dict_get(ctx, to, PDF_NAME(D));
    if (!config) config = pdf_dict_put_dict(ctx, to, PDF_NAME(D), 2);
    pdf_obj *order = pdf_dict_get(ctx, config, PDF_NAME(Order));
    if (!order) order = pdf_dict_put_array(ctx, config, PDF_NAME(Order), count);
    pdf_obj *off = pdf_dict_get(ctx, config, PDF_NAME(OFF));
    if (!off) off = pdf_dict_put_array(ctx, config, PDF_NAME(OFF), 1);

    pdf_obj *from_config = pdf_dict_get(ctx, from, PDF_NAME(D));
    int all_off = pdf_name_eq(ctx, pdf_dict_get(ctx, from_config, PDF_NAME(BaseState)), PDF_NAME(OFF));
    pdf_obj *from_off = pdf_dict_get(ctx, from_config, PDF_NAME(OFF));
    pdf_obj *from_on = pdf_dict_get(ctx, from_config, PDF_NAME(ON));
    for (int i = 0; i < count; i++) {
        pdf_obj *layer = pdf_array_get(ctx, from_layers, i);
        int hidden = all_off ? !pdf_array_contains(ctx, from_on, layer) : pdf_array_contains(ctx, from_off, layer);
        pdf_obj *copy = pdf_graft_mapped_object(ctx, map, layer);
        fz_try(ctx) {
            pdf_array_push(ctx, to_layers, copy);
            pdf_array_push(ctx, order, copy);
            if (hidden) pdf_array_push(ctx, off, copy);
        } fz_always(ctx) {
            pdf_drop_obj(ctx, copy);
        } fz_catch(ctx) {
            fz_rethrow(ctx);
        }
    }
}

int mupdf_pdf_append_document(fz_context *ctx, fz_document *doc, fz_document *source, int *out_count, const char **out_error) {
    if (!ctx || !doc || !source) return -1;
    int *pages = NULL;
    fz_var(pages);
    fz_try(ctx) {
        pdf_document *dst = require_pdf(ctx, doc), *src = require_pdf(ctx, source);
        int count = pdf_count_pages(ctx, src);
        pages = fz_malloc_array(ctx, count > 0 ? count : 1, int);
        for (int i = 0; i < count; i++) pages[i] = i;
        vp_copy_pages(ctx, dst, src, pages, count, pdf_count_pages(ctx, dst), vp_copy_layers);
        if (out_count) *out_count = count;
    } fz_always(ctx) {
        fz_free(ctx, pages);
    } fz_catch(ctx) {
        return failed(ctx, out_error);
    }
    return 0;
}
