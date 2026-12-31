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

// What the sidebar's Document tab lists besides layers and attachments: form fields (with what
// a signature field says about its signature), links and named destinations.

#include "MuPDFBridge.h"
#include <string.h>

static void copy_text(char *dst, size_t size, const char *src) {
    if (!dst || size == 0) return;
    dst[0] = 0;
    if (!src) return;
    fz_strlcpy(dst, src, size);
}

int mupdf_pdf_has_form_fields(fz_context *ctx, fz_document *doc) {
    if (!ctx || !doc) return 0;
    int found = 0;
    fz_try(ctx) {
        pdf_document *pdoc = pdf_document_from_fz_document(ctx, doc);
        if (pdoc) {
            pdf_obj *fields = pdf_dict_getp(ctx, pdf_trailer(ctx, pdoc), "Root/AcroForm/Fields");
            found = pdf_array_len(ctx, fields) > 0;
        }
    } fz_catch(ctx) {
        fz_report_error(ctx);
        found = 0;
    }
    return found;
}

int mupdf_pdf_has_links(fz_context *ctx, fz_document *doc) {
    if (!ctx || !doc) return 0;
    int found = 0;
    fz_try(ctx) {
        pdf_document *pdoc = pdf_document_from_fz_document(ctx, doc);
        if (pdoc) {
            int count = pdf_count_pages(ctx, pdoc);
            for (int i = 0; i < count && !found; i++) {
                pdf_obj *annots = pdf_dict_get(ctx, pdf_lookup_page_obj(ctx, pdoc, i), PDF_NAME(Annots));
                int n = pdf_array_len(ctx, annots);
                for (int k = 0; k < n; k++) {
                    if (pdf_name_eq(ctx, pdf_dict_get(ctx, pdf_array_get(ctx, annots, k), PDF_NAME(Subtype)), PDF_NAME(Link))) {
                        found = 1;
                        break;
                    }
                }
            }
        }
    } fz_catch(ctx) {
        fz_report_error(ctx);
        found = 0;
    }
    return found;
}

// The field's /TU (the name shown to people), from it or the field it's part of.
static const char *field_tooltip(fz_context *ctx, pdf_obj *field) {
    for (int depth = 0; field && depth < 32; depth++) {
        pdf_obj *tu = pdf_dict_get(ctx, field, PDF_NAME(TU));
        if (tu) return pdf_to_text_string(ctx, tu);
        field = pdf_dict_get(ctx, field, PDF_NAME(Parent));
    }
    return NULL;
}

// The /P of a DocMDP transform in the signature's references: 1 to 3 when the signature certifies
// the document, 0 when it doesn't.
static int certification_level(fz_context *ctx, pdf_obj *sig) {
    pdf_obj *refs = pdf_dict_get(ctx, sig, PDF_NAME(Reference));
    int n = pdf_array_len(ctx, refs);
    for (int i = 0; i < n; i++) {
        pdf_obj *ref = pdf_array_get(ctx, refs, i);
        if (pdf_name_eq(ctx, pdf_dict_get(ctx, ref, PDF_NAME(TransformMethod)), PDF_NAME(DocMDP))) {
            int p = pdf_dict_get_int(ctx, pdf_dict_get(ctx, ref, PDF_NAME(TransformParams)), PDF_NAME(P));
            return (p >= 1 && p <= 3) ? p : 2;
        }
    }
    return 0;
}

int mupdf_page_list_form_fields(fz_context *ctx, fz_document *doc, int pageno, mupdf_form_field *out, int capacity) {
    if (!ctx || !doc) return -1;
    pdf_page *page = NULL;
    char *name = NULL;
    int count = 0;
    fz_var(page);
    fz_var(name);
    fz_var(count);
    fz_try(ctx) {
        pdf_document *pdoc = pdf_document_from_fz_document(ctx, doc);
        if (!pdoc) fz_throw(ctx, FZ_ERROR_ARGUMENT, "Document is not a PDF");
        page = pdf_load_page(ctx, pdoc, pageno);
        for (pdf_annot *w = pdf_first_widget(ctx, page); w; w = pdf_next_widget(ctx, w)) {
            if (out && count < capacity) {
                mupdf_form_field *f = &out[count];
                memset(f, 0, sizeof *f);
                pdf_obj *obj = pdf_annot_obj(ctx, w);
                fz_rect r = pdf_bound_widget(ctx, w);
                f->page = pageno;
                f->type = (int)pdf_widget_type(ctx, w);
                f->x0 = r.x0; f->y0 = r.y0; f->x1 = r.x1; f->y1 = r.y1;
                f->flags = pdf_field_flags(ctx, obj);
                f->object_number = pdf_to_num(ctx, obj);
                name = pdf_load_field_name(ctx, obj);
                copy_text(f->name, sizeof f->name, name);
                fz_free(ctx, name);
                name = NULL;
                copy_text(f->label, sizeof f->label, field_tooltip(ctx, obj));
                f->signed_time = -1;
                f->changed_since_signing = -1;
                if (f->type == PDF_WIDGET_TYPE_SIGNATURE) {
                    f->is_signed = pdf_signature_is_signed(ctx, pdoc, obj);
                    if (f->is_signed) {
                        pdf_obj *sig = pdf_dict_get_inheritable(ctx, obj, PDF_NAME(V));
                        copy_text(f->signer, sizeof f->signer, pdf_dict_get_text_string(ctx, sig, PDF_NAME(Name)));
                        copy_text(f->reason, sizeof f->reason, pdf_dict_get_text_string(ctx, sig, PDF_NAME(Reason)));
                        copy_text(f->location, sizeof f->location, pdf_dict_get_text_string(ctx, sig, PDF_NAME(Location)));
                        if (pdf_dict_get(ctx, sig, PDF_NAME(M)))
                            f->signed_time = pdf_dict_get_date(ctx, sig, PDF_NAME(M));
                        f->certification = certification_level(ctx, sig);
                        fz_try(ctx)
                            f->changed_since_signing = pdf_signature_incremental_change_since_signing(ctx, pdoc, obj) ? 1 : 0;
                        fz_catch(ctx) {
                            fz_report_error(ctx);
                            f->changed_since_signing = -1;
                        }
                    }
                } else {
                    copy_text(f->value, sizeof f->value, pdf_field_value(ctx, obj));
                }
            }
            count++;
        }
    } fz_always(ctx) {
        fz_free(ctx, name);
        fz_drop_page(ctx, (fz_page *)page);
    } fz_catch(ctx) {
        fz_report_error(ctx);
        return -1;
    }
    return count;
}

// Adds the names in `dict` (a name tree flattened into a dictionary, or the PDF 1.1 /Dests
// dictionary) to `out` from `*count` on, leaving out any that are in `skip` (already added). A
// dictionary's keys are unique, so nothing else needs checking: documents can have hundreds of
// thousands of destinations.
static void add_dest_names(fz_context *ctx, fz_document *doc, pdf_obj *dict, pdf_obj *skip, mupdf_named_dest *out, int capacity, int *count) {
    int n = pdf_dict_len(ctx, dict);
    for (int i = 0; i < n; i++) {
        pdf_obj *key = pdf_dict_get_key(ctx, dict, i);
        const char *name = pdf_to_name(ctx, key);
        if (!name || !*name) continue;
        if (skip && pdf_dict_get(ctx, skip, key)) continue;
        if (out && *count < capacity) {
            mupdf_named_dest *d = &out[*count];
            memset(d, 0, sizeof *d);
            copy_text(d->name, sizeof d->name, name);
            d->page = -1;
            char *uri = NULL;
            fz_var(uri);
            fz_try(ctx) {
                uri = pdf_new_uri_from_path_and_named_dest(ctx, NULL, name);
                float x = 0, y = 0;
                fz_location loc = fz_resolve_link(ctx, doc, uri, &x, &y);
                d->page = loc.page;
                d->x = x;
                d->y = y;
            } fz_always(ctx) {
                fz_free(ctx, uri);
            } fz_catch(ctx) {
                fz_report_error(ctx);
                d->page = -1;
            }
        }
        (*count)++;
    }
}

int mupdf_pdf_list_named_dests(fz_context *ctx, fz_document *doc, mupdf_named_dest *out, int capacity) {
    if (!ctx || !doc) return 0;
    pdf_obj *tree = NULL;
    int count = 0;
    fz_var(tree);
    fz_var(count);
    fz_try(ctx) {
        pdf_document *pdoc = pdf_document_from_fz_document(ctx, doc);
        if (pdoc) {
            tree = pdf_load_name_tree(ctx, pdoc, PDF_NAME(Dests));
            add_dest_names(ctx, doc, tree, NULL, out, capacity, &count);
            pdf_obj *old = pdf_dict_getp(ctx, pdf_trailer(ctx, pdoc), "Root/Dests");
            add_dest_names(ctx, doc, old, tree, out, capacity, &count);
        }
    } fz_always(ctx) {
        pdf_drop_obj(ctx, tree);
    } fz_catch(ctx) {
        fz_report_error(ctx);
    }
    return count;
}

// MuPDF accepts changes to form fields after signing, and nothing else: not even another
// signature, as its field is a new widget on a page. Acrobat also accepts signatures being
// added, and comments being added, changed or deleted, unless a certification allows less.
// These tell whether a save (`version`, as xref sections count: 0 the latest) changed only
// comments, added only signatures and filled in only fields that aren't locked. MuPDF judges a
// save as a whole, so one with a comment as well as a field filled in needs all of these.

/* As pdf_objcmp, but a number is the same however it's written: saving a page writes 612.0 as 612. */
static int objects_differ(fz_context *ctx, pdf_obj *a, pdf_obj *b) {
    if (!a || !b || pdf_is_indirect(ctx, a) || pdf_is_indirect(ctx, b)) return a != b && pdf_objcmp(ctx, a, b);
    if (pdf_is_number(ctx, a) && pdf_is_number(ctx, b))
        return pdf_is_int(ctx, a) && pdf_is_int(ctx, b) ? pdf_objcmp(ctx, a, b) : pdf_to_real(ctx, a) != pdf_to_real(ctx, b);
    if (pdf_is_array(ctx, a) && pdf_is_array(ctx, b)) {
        int n = pdf_array_len(ctx, a);
        if (n != pdf_array_len(ctx, b)) return 1;
        for (int i = 0; i < n; i++)
            if (objects_differ(ctx, pdf_array_get(ctx, a, i), pdf_array_get(ctx, b, i))) return 1;
        return 0;
    }
    if (pdf_is_dict(ctx, a) && pdf_is_dict(ctx, b)) {
        int n = pdf_dict_len(ctx, a);
        if (n != pdf_dict_len(ctx, b)) return 1;
        for (int i = 0; i < n; i++) {
            pdf_obj *other = pdf_dict_get(ctx, b, pdf_dict_get_key(ctx, a, i));
            if (!other || objects_differ(ctx, pdf_dict_get_val(ctx, a, i), other)) return 1;
        }
        return 0;
    }
    return pdf_objcmp(ctx, a, b);
}

/* What a save changed besides what MuPDF accepts. */
typedef struct {
    int comments;    /* comments added, changed or deleted */
    int signatures;  /* signature fields added, signed */
    int fields;      /* form fields filled in */
} later_change_kinds;

static pdf_obj *object_in_version(fz_context *ctx, pdf_document *doc, int num, int version) {
    int base = doc->xref_base;
    pdf_obj *obj = NULL;
    doc->xref_base = version;
    fz_try(ctx)
        obj = pdf_load_object(ctx, doc, num);
    fz_always(ctx)
        doc->xref_base = base;
    fz_catch(ctx)
        obj = NULL;
    if (obj && pdf_is_null(ctx, obj)) { pdf_drop_obj(ctx, obj); obj = NULL; }
    return obj;
}

static int is_comment(fz_context *ctx, pdf_obj *obj) {
    if (!pdf_is_dict(ctx, obj)) return 0;
    pdf_obj *subtype = pdf_dict_get(ctx, obj, PDF_NAME(Subtype));
    pdf_obj *type = pdf_dict_get(ctx, obj, PDF_NAME(Type));
    if (!pdf_is_name(ctx, subtype) || pdf_name_eq(ctx, subtype, PDF_NAME(Widget))) return 0;
    if (type && !pdf_name_eq(ctx, type, PDF_NAME(Annot))) return 0;
    // Streams have subtypes too (Form, Image): an annotation is a dictionary with a /Rect.
    return !pdf_is_stream(ctx, obj) && pdf_is_array(ctx, pdf_dict_get(ctx, obj, PDF_NAME(Rect)));
}

/* Whether `obj`, a widget or field, is a signed signature field made in save `version`. */
static int is_added_signature(fz_context *ctx, pdf_document *doc, pdf_obj *obj, int version) {
    if (!pdf_is_indirect(ctx, obj)) return 0;
    pdf_obj *before = object_in_version(ctx, doc, pdf_to_num(ctx, obj), version + 1);
    if (before) { pdf_drop_obj(ctx, before); return 0; }
    int base = doc->xref_base;
    int ok = 0;
    doc->xref_base = version;
    fz_try(ctx) {
        pdf_obj *v = pdf_dict_get_inheritable(ctx, obj, PDF_NAME(V));
        ok = pdf_name_eq(ctx, pdf_dict_get_inheritable(ctx, obj, PDF_NAME(FT)), PDF_NAME(Sig))
            && pdf_is_array(ctx, pdf_dict_get(ctx, v, PDF_NAME(ByteRange))) && pdf_dict_get(ctx, v, PDF_NAME(Contents));
    } fz_always(ctx) {
        doc->xref_base = base;
    } fz_catch(ctx) {
        ok = 0;
    }
    return ok;
}

/* Whether `obj`, an entry of an /Annots array, is a widget as save `version` has it: an entry
   that refers to an object is looked up in that save, not the latest. */
static int is_widget_in(fz_context *ctx, pdf_document *doc, pdf_obj *obj, int version) {
    if (!pdf_is_indirect(ctx, obj)) return pdf_name_eq(ctx, pdf_dict_get(ctx, obj, PDF_NAME(Subtype)), PDF_NAME(Widget));
    pdf_obj *resolved = object_in_version(ctx, doc, pdf_to_num(ctx, obj), version);
    int is = pdf_name_eq(ctx, pdf_dict_get(ctx, resolved, PDF_NAME(Subtype)), PDF_NAME(Widget));
    pdf_drop_obj(ctx, resolved);
    return is;
}

/* The widgets in `new` (an /Annots or /Fields array in save `version`) are those in `old` (the
   one in the save before), in order, with signed signature fields made in save `version` added
   among them, if any (noted in `kinds`). */
static int same_widgets_or_signatures_added(fz_context *ctx, pdf_document *doc, pdf_obj *old, pdf_obj *new, int version,
                                            int widgets_only, later_change_kinds *kinds) {
    int o = 0, n_old = pdf_array_len(ctx, old);
    for (int i = 0, n = pdf_array_len(ctx, new); i < n; i++) {
        pdf_obj *item = pdf_array_get(ctx, new, i);
        if (widgets_only && !is_widget_in(ctx, doc, item, version)) continue;
        while (widgets_only && o < n_old && !is_widget_in(ctx, doc, pdf_array_get(ctx, old, o), version + 1)) o++;
        // The same object, or for one written in the array itself, the same contents.
        if (o < n_old && pdf_is_indirect(ctx, pdf_array_get(ctx, old, o)) == pdf_is_indirect(ctx, item)
            && !objects_differ(ctx, pdf_array_get(ctx, old, o), item)) { o++; continue; }
        if (!is_added_signature(ctx, doc, item, version)) return 0;
        kinds->signatures = 1;
    }
    while (widgets_only && o < n_old && !is_widget_in(ctx, doc, pdf_array_get(ctx, old, o), version + 1)) o++;
    return o == n_old;
}

/* Whether the comments (entries other than widgets) in two /Annots arrays differ: `new` in save
   `version`, `old` in the one before. */
static int comments_differ(fz_context *ctx, pdf_document *doc, pdf_obj *old, pdf_obj *new, int version) {
    int i = 0, j = 0, n_old = pdf_array_len(ctx, old), n_new = pdf_array_len(ctx, new);
    for (;;) {
        while (i < n_old && is_widget_in(ctx, doc, pdf_array_get(ctx, old, i), version + 1)) i++;
        while (j < n_new && is_widget_in(ctx, doc, pdf_array_get(ctx, new, j), version)) j++;
        if (i == n_old || j == n_new) return i != n_old || j != n_new;
        if (objects_differ(ctx, pdf_array_get(ctx, old, i++), pdf_array_get(ctx, new, j++))) return 1;
    }
}

/* Every key of `old` and `new` but those in `skip` the same. */
static int same_except(fz_context *ctx, pdf_obj *old, pdf_obj *new, pdf_obj *skip1, pdf_obj *skip2) {
    for (int pass = 0; pass < 2; pass++) {
        pdf_obj *a = pass ? new : old, *b = pass ? old : new;
        for (int i = 0, n = pdf_dict_len(ctx, a); i < n; i++) {
            pdf_obj *key = pdf_dict_get_key(ctx, a, i);
            if (pdf_name_eq(ctx, key, skip1) || (skip2 && pdf_name_eq(ctx, key, skip2))) continue;
            pdf_obj *va = pdf_dict_get_val(ctx, a, i), *vb = pdf_dict_get(ctx, b, key);
            if (!vb || objects_differ(ctx, va, vb)) return 0;
            // An indirect value must be the same object, not just the same number.
            if (pdf_is_indirect(ctx, va) != pdf_is_indirect(ctx, vb)) return 0;
        }
    }
    return 1;
}

/* A form (AcroForm) whose only change is signature fields added, and SigFlags set. */
static int form_changed_only_by_signatures(fz_context *ctx, pdf_document *doc, pdf_obj *old, pdf_obj *new, int version, later_change_kinds *kinds) {
    if (!pdf_is_dict(ctx, old) || !pdf_is_dict(ctx, new) || !same_except(ctx, old, new, PDF_NAME(Fields), PDF_NAME(SigFlags))) return 0;
    int old_flags = pdf_dict_get_int(ctx, old, PDF_NAME(SigFlags)), new_flags = pdf_dict_get_int(ctx, new, PDF_NAME(SigFlags));
    if ((old_flags & ~new_flags) != 0 || (new_flags & ~(old_flags | 3)) != 0) return 0;
    return same_widgets_or_signatures_added(ctx, doc, pdf_dict_get(ctx, old, PDF_NAME(Fields)), pdf_dict_get(ctx, new, PDF_NAME(Fields)), version, 0, kinds);
}

/* A catalog whose only change is in a form within it, as `form_changed_only_by_signatures`. */
static int catalog_changed_only_by_signatures(fz_context *ctx, pdf_document *doc, pdf_obj *old, pdf_obj *new, int version, later_change_kinds *kinds) {
    if (!pdf_name_eq(ctx, pdf_dict_get(ctx, new, PDF_NAME(Type)), PDF_NAME(Catalog)) || !same_except(ctx, old, new, PDF_NAME(AcroForm), NULL)) return 0;
    pdf_obj *old_form = pdf_dict_get(ctx, old, PDF_NAME(AcroForm)), *new_form = pdf_dict_get(ctx, new, PDF_NAME(AcroForm));
    if (pdf_is_indirect(ctx, old_form) || pdf_is_indirect(ctx, new_form))
        return pdf_is_indirect(ctx, old_form) && pdf_is_indirect(ctx, new_form) && pdf_to_num(ctx, old_form) == pdf_to_num(ctx, new_form);
    return form_changed_only_by_signatures(ctx, doc, old_form, new_form, version, kinds);
}

/* The /Annots of `page` as save `version` has it, to be dropped. One kept apart from the page is
   looked up in that save: a later one can write the array in the page, and delete it. */
static pdf_obj *annots_in(fz_context *ctx, pdf_document *doc, pdf_obj *page, int version) {
    pdf_obj *annots = pdf_dict_get(ctx, page, PDF_NAME(Annots));  // still a reference, if it's one
    return pdf_is_indirect(ctx, annots) ? object_in_version(ctx, doc, pdf_to_num(ctx, annots), version) : pdf_keep_obj(ctx, annots);
}

/* A page whose only change is in its comments, or signatures added: everything but /Annots
   the same, and the same widgets (form fields) in /Annots, but for signature fields added. */
static int page_changed_only_in_comments(fz_context *ctx, pdf_document *doc, pdf_obj *old, pdf_obj *new, int version, later_change_kinds *kinds) {
    if (!pdf_name_eq(ctx, pdf_dict_get(ctx, old, PDF_NAME(Type)), PDF_NAME(Page))) return 0;
    if (!pdf_name_eq(ctx, pdf_dict_get(ctx, new, PDF_NAME(Type)), PDF_NAME(Page))) return 0;
    for (int pass = 0; pass < 2; pass++) {
        pdf_obj *a = pass ? new : old, *b = pass ? old : new;
        for (int i = 0, n = pdf_dict_len(ctx, a); i < n; i++) {
            pdf_obj *key = pdf_dict_get_key(ctx, a, i);
            if (pdf_name_eq(ctx, key, PDF_NAME(Annots))) continue;
            pdf_obj *va = pdf_dict_get_val(ctx, a, i), *vb = pdf_dict_get(ctx, b, key);
            if (!vb || objects_differ(ctx, va, vb)) return 0;
            // An indirect value must be the same object, not just the same number.
            if (pdf_is_indirect(ctx, va) != pdf_is_indirect(ctx, vb)) return 0;
        }
    }
    pdf_obj *old_annots = annots_in(ctx, doc, old, version + 1), *new_annots = annots_in(ctx, doc, new, version);
    int ok = 0;
    fz_var(ok);
    fz_try(ctx) {
        ok = same_widgets_or_signatures_added(ctx, doc, old_annots, new_annots, version, 1, kinds);
        // Anything else changed in /Annots is comments.
        if (ok && comments_differ(ctx, doc, old_annots, new_annots, version)) kinds->comments = 1;
    } fz_always(ctx) {
        pdf_drop_obj(ctx, old_annots);
        pdf_drop_obj(ctx, new_annots);
    } fz_catch(ctx) {
        fz_rethrow(ctx);
    }
    return ok;
}

/* Whether stream `num` is an appearance of a comment, and not something a page draws: the
   appearance of one of the comments on the pages, in `version`. */
static int is_comment_appearance(fz_context *ctx, pdf_document *doc, int num, int version) {
    int base = doc->xref_base;
    int found = 0;
    doc->xref_base = version;
    fz_try(ctx) {
        for (int p = 0, n = pdf_count_pages(ctx, doc); p < n && found >= 0; p++) {
            pdf_obj *page = pdf_lookup_page_obj(ctx, doc, p);
            pdf_obj *contents = pdf_dict_get(ctx, page, PDF_NAME(Contents));
            if (pdf_to_num(ctx, contents) == num) { found = -1; break; }
            for (int i = 0, m = pdf_array_len(ctx, contents); i < m; i++)
                if (pdf_to_num(ctx, pdf_array_get(ctx, contents, i)) == num) { found = -1; break; }
            if (found < 0) break;
            pdf_obj *xobjects = pdf_dict_getp(ctx, page, "Resources/XObject");
            for (int i = 0, m = pdf_dict_len(ctx, xobjects); i < m; i++)
                if (pdf_to_num(ctx, pdf_dict_get_val(ctx, xobjects, i)) == num) { found = -1; break; }
            pdf_obj *annots = pdf_dict_get(ctx, page, PDF_NAME(Annots));
            for (int i = 0, m = pdf_array_len(ctx, annots); i < m && found == 0; i++) {
                pdf_obj *annot = pdf_array_get(ctx, annots, i);
                if (!is_comment(ctx, annot)) continue;
                pdf_obj *ap = pdf_dict_get(ctx, annot, PDF_NAME(AP));
                for (int k = 0, nk = pdf_dict_len(ctx, ap); k < nk && !found; k++) {
                    pdf_obj *entry = pdf_dict_get_val(ctx, ap, k);
                    if (pdf_to_num(ctx, entry) == num) found = 1;
                    else if (pdf_is_dict(ctx, entry) && !pdf_is_stream(ctx, entry))
                        for (int s = 0, ns = pdf_dict_len(ctx, entry); s < ns; s++)
                            if (pdf_to_num(ctx, pdf_dict_get_val(ctx, entry, s)) == num) found = 1;
                }
            }
        }
    } fz_always(ctx) {
        doc->xref_base = base;
    } fz_catch(ctx) {
        found = 0;
    }
    return found > 0;
}

/* Whether `num` is a page's /Annots array, kept apart from the page, in `version`. */
static int is_page_annots(fz_context *ctx, pdf_document *doc, int num, int version) {
    int base = doc->xref_base;
    int found = 0;
    doc->xref_base = version;
    fz_try(ctx) {
        for (int p = 0, n = pdf_count_pages(ctx, doc); p < n && !found; p++)
            found = pdf_to_num(ctx, pdf_dict_get(ctx, pdf_lookup_page_obj(ctx, doc, p), PDF_NAME(Annots))) == num;
    } fz_always(ctx) {
        doc->xref_base = base;
    } fz_catch(ctx) {
        found = 0;
    }
    return found;
}

/* Whether `info`, a document information dictionary, has nothing in it but what one has: text, and
   the name /Trapped. One that's also a font or a page, say, would change what's shown. */
static int is_plain_info(fz_context *ctx, pdf_obj *info) {
    if (!pdf_is_dict(ctx, info) || pdf_is_stream(ctx, info)) return 0;
    for (int i = 0, n = pdf_dict_len(ctx, info); i < n; i++) {
        if (strcmp(pdf_to_name(ctx, pdf_dict_get_key(ctx, info, i)), "Trapped") == 0) continue;
        if (!pdf_is_string(ctx, pdf_dict_get_val(ctx, info, i))) return 0;
    }
    return 1;
}

static int is_metadata(fz_context *ctx, pdf_obj *obj) {
    return pdf_is_stream(ctx, obj) && pdf_name_eq(ctx, pdf_dict_get(ctx, obj, PDF_NAME(Type)), PDF_NAME(Metadata));
}

/* Whether `obj` refers to an object marked in `watched`, other than as its /Metadata. */
static int refers_to_watched(fz_context *ctx, pdf_obj *obj, const unsigned char *watched, int count, int depth) {
    if (depth > 64) return 1;
    if (pdf_is_indirect(ctx, obj)) {
        int num = pdf_to_num(ctx, obj);
        return num > 0 && num < count && watched[num];
    }
    if (pdf_is_dict(ctx, obj)) {
        for (int i = 0, n = pdf_dict_len(ctx, obj); i < n; i++)
            if (!pdf_name_eq(ctx, pdf_dict_get_key(ctx, obj, i), PDF_NAME(Metadata))
                && refers_to_watched(ctx, pdf_dict_get_val(ctx, obj, i), watched, count, depth + 1)) return 1;
    } else if (pdf_is_array(ctx, obj)) {
        for (int i = 0, n = pdf_array_len(ctx, obj); i < n; i++)
            if (refers_to_watched(ctx, pdf_array_get(ctx, obj, i), watched, count, depth + 1)) return 1;
    }
    return 0;
}

/* Whether the document, as it was before save `version`, already referred to one of the objects
   marked in `watched`: ones that save made, or changed as being only information about the
   document. Something shown would then have changed without what refers to it changing. */
static int was_referred_to(fz_context *ctx, pdf_document *doc, const unsigned char *watched, int count, int version) {
    pdf_obj *obj = NULL;
    int found = 0;
    fz_var(obj);
    fz_var(found);
    fz_try(ctx) {
        for (int num = 1; num < count && !found; num++) {
            obj = object_in_version(ctx, doc, num, version + 1);
            // Comments can be left referring to deleted ones, and only show in themselves.
            if (obj && !is_comment(ctx, obj)) found = refers_to_watched(ctx, obj, watched, count, 0);
            pdf_drop_obj(ctx, obj);
            obj = NULL;
        }
    } fz_always(ctx) {
        pdf_drop_obj(ctx, obj);
    } fz_catch(ctx) {
        fz_rethrow(ctx);
    }
    return found;
}

/* Whether a widget draws stream `num`: its appearance, or one for a state of it. */
static int draws_as(fz_context *ctx, pdf_obj *widget, int num) {
    pdf_obj *ap = pdf_dict_get(ctx, widget, PDF_NAME(AP));
    for (int i = 0, n = pdf_dict_len(ctx, ap); i < n; i++) {
        pdf_obj *entry = pdf_dict_get_val(ctx, ap, i);
        if (pdf_to_num(ctx, entry) == num) return 1;
        if (!pdf_is_dict(ctx, entry) || pdf_is_stream(ctx, entry)) continue;
        for (int k = 0, m = pdf_dict_len(ctx, entry); k < m; k++)
            if (pdf_to_num(ctx, pdf_dict_get_val(ctx, entry, k)) == num) return 1;
    }
    return 0;
}

/* Looks in `field` and its kids for object `num`: a field or widget, or with `as_appearance`, what
   one draws. `locked` is whether a field it's in is. Counts those found that can be filled in,
   and those that can't: locked, or a signature. */
static void find_fillable(fz_context *ctx, pdf_obj *field, int num, int as_appearance, pdf_locked_fields *locks, int locked,
                          int depth, int *fillable, int *fixed) {
    if (depth > 32 || !pdf_is_dict(ctx, field) || pdf_mark_obj(ctx, field)) return;
    char *name = NULL;
    fz_var(name);
    fz_try(ctx) {
        name = pdf_load_field_name(ctx, field);
        locked = locked || pdf_is_field_locked(ctx, locks, name)
            || pdf_name_eq(ctx, pdf_dict_get_inheritable(ctx, field, PDF_NAME(FT)), PDF_NAME(Sig));
        if (as_appearance ? draws_as(ctx, field, num) : pdf_to_num(ctx, field) == num) (*(locked ? fixed : fillable))++;
        pdf_obj *kids = pdf_dict_get(ctx, field, PDF_NAME(Kids));
        for (int i = 0, n = pdf_array_len(ctx, kids); i < n; i++)
            find_fillable(ctx, pdf_array_get(ctx, kids, i), num, as_appearance, locks, locked, depth + 1, fillable, fixed);
    } fz_always(ctx) {
        fz_free(ctx, name);
        pdf_unmark_obj(ctx, field);
    } fz_catch(ctx) {
        fz_rethrow(ctx);
    }
}

/* Whether object `num` is, in `version`, a field of the form that can be filled in, or with
   `as_appearance`, drawn by such fields and no others. */
static int is_fillable(fz_context *ctx, pdf_document *doc, int num, int as_appearance, pdf_locked_fields *locks, int version) {
    int base = doc->xref_base, fillable = 0, fixed = 0;
    fz_var(fillable);
    fz_var(fixed);
    doc->xref_base = version;
    fz_try(ctx) {
        pdf_obj *fields = pdf_dict_getp(ctx, pdf_trailer(ctx, doc), "Root/AcroForm/Fields");
        for (int i = 0, n = pdf_array_len(ctx, fields); i < n; i++)
            find_fillable(ctx, pdf_array_get(ctx, fields, i), num, as_appearance, locks, 0, 0, &fillable, &fixed);
    } fz_always(ctx) {
        doc->xref_base = base;
    } fz_catch(ctx) {
        fillable = 0;
    }
    return fillable > 0 && fixed == 0;
}

/* Whether field `num` was only filled in: its value and how that's drawn changed, and nothing
   else, such as where it is or what it's called. */
static int field_only_filled(fz_context *ctx, pdf_document *doc, int num, pdf_obj *old, pdf_obj *new, pdf_locked_fields *locks, int version) {
    static const char *const filled[] = { "V", "RV", "I", "AP", "AS", NULL };
    for (int pass = 0; pass < 2; pass++) {
        pdf_obj *a = pass ? new : old, *b = pass ? old : new;
        for (int i = 0, n = pdf_dict_len(ctx, a); i < n; i++) {
            pdf_obj *key = pdf_dict_get_key(ctx, a, i), *va = pdf_dict_get_val(ctx, a, i), *vb = pdf_dict_get(ctx, b, key);
            int can_change = 0;
            for (int k = 0; filled[k] && !can_change; k++) can_change = strcmp(pdf_to_name(ctx, key), filled[k]) == 0;
            if (can_change) continue;
            if (!vb || pdf_is_indirect(ctx, va) != pdf_is_indirect(ctx, vb) || objects_differ(ctx, va, vb)) return 0;
        }
    }
    // Fields within it could take its value as theirs, and be locked themselves.
    int base = doc->xref_base, has_fields = 0;
    doc->xref_base = version + 1;
    fz_try(ctx) {
        pdf_obj *kids = pdf_dict_get(ctx, old, PDF_NAME(Kids));
        for (int i = 0, n = pdf_array_len(ctx, kids); i < n && !has_fields; i++)
            has_fields = pdf_dict_get(ctx, pdf_array_get(ctx, kids, i), PDF_NAME(T)) != NULL;
    } fz_always(ctx) {
        doc->xref_base = base;
    } fz_catch(ctx) {
        has_fields = 1;
    }
    return !has_fields && is_fillable(ctx, doc, num, 0, locks, version + 1);
}

/* `locks`: the fields the signature says can't be filled in. */
static int version_changed_only_what_is_allowed(fz_context *ctx, pdf_document *doc, int version, pdf_locked_fields *locks, later_change_kinds *kinds) {
    if (version < 0 || version + 1 >= doc->num_xref_sections) return 0;
    pdf_xref *xref = &doc->xref_sections[version];
    pdf_obj *before = doc->xref_sections[version + 1].trailer;
    unsigned char *watched = NULL;
    int count = pdf_xref_len(ctx, doc), has_watched = 0;
    int ok = 1;
    fz_var(watched);
    pdf_obj *old = NULL, *new = NULL, *root = NULL;
    fz_var(old);
    fz_var(new);
    fz_var(root);
    fz_var(ok);
    fz_try(ctx) {
        int root_num = pdf_to_num(ctx, pdf_dict_get(ctx, xref->trailer, PDF_NAME(Root)));
        // Another catalog is another document.
        if (root_num == 0 || root_num != pdf_to_num(ctx, pdf_dict_get(ctx, before, PDF_NAME(Root)))) ok = 0;
        int info_num = pdf_to_num(ctx, pdf_dict_get(ctx, xref->trailer, PDF_NAME(Info)));
        watched = fz_calloc(ctx, count > 0 ? count : 1, 1);
        root = object_in_version(ctx, doc, root_num, version);
        int metadata_num = pdf_to_num(ctx, pdf_dict_get(ctx, root, PDF_NAME(Metadata)));
        pdf_obj *form_ref = pdf_dict_get(ctx, root, PDF_NAME(AcroForm));
        int form_num = pdf_is_indirect(ctx, form_ref) ? pdf_to_num(ctx, form_ref) : 0;
        pdf_drop_obj(ctx, root);
        root = NULL;
        for (pdf_xref_subsec *sub = xref->subsec; sub && ok; sub = sub->next) {
            for (int i = 0; i < sub->len && ok; i++) {
                pdf_xref_entry *entry = &sub->table[i];
                int num = sub->start + i;
                if (num == 0 || entry->type == 0) continue;
                old = object_in_version(ctx, doc, num, version + 1);
                new = entry->type == 'f' ? NULL : object_in_version(ctx, doc, num, version);
                if (!old) {
                    // Made in this save: it matters only through what refers to it, which is checked
                    // here if it changed, and below if it didn't.
                    if (new && num < count) watched[num] = has_watched = 1;
                } else if ((num == info_num && is_plain_info(ctx, old) && is_plain_info(ctx, new))
                           || (num == metadata_num && is_metadata(ctx, old) && is_metadata(ctx, new))) {
                    if (num < count) watched[num] = has_watched = 1;
                } else if (pdf_is_stream(ctx, new) && (pdf_name_eq(ctx, pdf_dict_get(ctx, new, PDF_NAME(Type)), PDF_NAME(ObjStm))
                                                   || pdf_name_eq(ctx, pdf_dict_get(ctx, new, PDF_NAME(Type)), PDF_NAME(XRef)))) {
                    ok = 1;
                } else if (is_comment(ctx, old)) {
                    ok = !new || is_comment(ctx, new);
                    kinds->comments = 1;
                } else if (pdf_is_stream(ctx, old)) {
                    if (is_comment_appearance(ctx, doc, num, version + 1)) {
                        ok = !new || is_comment_appearance(ctx, doc, num, version);
                        kinds->comments = 1;
                    } else {
                        // What else might draw it is checked by `version_kept_pages`.
                        ok = (!new || pdf_is_stream(ctx, new)) && is_fillable(ctx, doc, num, 1, locks, version + 1);
                        kinds->fields = 1;
                    }
                } else if (new && pdf_is_dict(ctx, old) && num == root_num) {
                    ok = catalog_changed_only_by_signatures(ctx, doc, old, new, version, kinds);
                } else if (new && pdf_is_dict(ctx, old) && num == form_num) {
                    ok = form_changed_only_by_signatures(ctx, doc, old, new, version, kinds);
                } else if (new && pdf_is_dict(ctx, old) && field_only_filled(ctx, doc, num, old, new, locks, version)) {
                    kinds->fields = 1;
                } else if (new && pdf_is_dict(ctx, old)) {
                    ok = page_changed_only_in_comments(ctx, doc, old, new, version, kinds);
                } else if (new && pdf_is_array(ctx, old) && pdf_is_array(ctx, new)) {
                    // A page's /Annots on its own: the same widgets, but for signatures added, in
                    // the same page's.
                    ok = is_page_annots(ctx, doc, num, version) && is_page_annots(ctx, doc, num, version + 1)
                        && same_widgets_or_signatures_added(ctx, doc, old, new, version, 1, kinds);
                    if (ok && comments_differ(ctx, doc, old, new, version)) kinds->comments = 1;
                } else if (!new && pdf_is_array(ctx, old)) {
                    // Deleted, as the page now holds its own: that change is checked with the page.
                    ok = is_page_annots(ctx, doc, num, version + 1) && !is_page_annots(ctx, doc, num, version);
                } else {
                    ok = 0;
                }
                pdf_drop_obj(ctx, old); old = NULL;
                pdf_drop_obj(ctx, new); new = NULL;
            }
        }
        if (ok && has_watched && was_referred_to(ctx, doc, watched, count, version)) ok = 0;
    } fz_always(ctx) {
        fz_free(ctx, watched);
        pdf_drop_obj(ctx, root);
        pdf_drop_obj(ctx, old);
        pdf_drop_obj(ctx, new);
    } fz_catch(ctx) {
        fz_report_error(ctx);
        ok = 0;
    }
    return ok;
}

/* What the pages of a save draw. MuPDF accepts changes to whatever the document's information, its
   metadata or its form refer to, without asking what else does; a page's contents could be one. */
enum { SHOWN = 1, SHOWN_PAGE = 2 };

typedef struct {
    unsigned char *marks;  /* SHOWN, or SHOWN_PAGE for a page or a node of the page tree, by object number */
    int *pending;
    int count, pending_count;
} shown_objects;

/* Marks the objects `obj` refers to, leaving out what isn't drawn, or (/Annots) is checked apart. */
static void mark_shown(fz_context *ctx, shown_objects *shown, pdf_obj *obj, int mark, int depth) {
    static const char *const not_drawn[] = { "Annots", "Parent", "Metadata", "PieceInfo", "Thumb", "B", "AA", NULL };
    if (depth > 64) fz_throw(ctx, FZ_ERROR_LIMIT, "objects nested too deep");
    if (pdf_is_indirect(ctx, obj)) {
        int num = pdf_to_num(ctx, obj);
        if (num <= 0 || num >= shown->count || shown->marks[num] >= mark) return;
        shown->marks[num] = (unsigned char)mark;
        shown->pending[shown->pending_count++] = num;
    } else if (pdf_is_dict(ctx, obj)) {
        for (int i = 0, n = pdf_dict_len(ctx, obj); i < n; i++) {
            pdf_obj *key = pdf_dict_get_key(ctx, obj, i);
            // Only a page's own: a picture, say, can be named any of these.
            int skip = 0;
            for (int k = 0; mark == SHOWN_PAGE && not_drawn[k] && !skip; k++) skip = strcmp(pdf_to_name(ctx, key), not_drawn[k]) == 0;
            if (skip) continue;
            mark_shown(ctx, shown, pdf_dict_get_val(ctx, obj, i), mark == SHOWN_PAGE && pdf_name_eq(ctx, key, PDF_NAME(Kids)) ? SHOWN_PAGE : SHOWN, depth + 1);
        }
    } else if (pdf_is_array(ctx, obj)) {
        for (int i = 0, n = pdf_array_len(ctx, obj); i < n; i++) mark_shown(ctx, shown, pdf_array_get(ctx, obj, i), mark, depth + 1);
    }
}

/* The same value: an object referred to must be the same one, not just alike. */
static int same_value(fz_context *ctx, pdf_obj *a, pdf_obj *b) {
    if (!a || !b) return a == b;
    return pdf_is_indirect(ctx, a) == pdf_is_indirect(ctx, b) && !objects_differ(ctx, a, b);
}

/* Page or page tree node `new` draws as `old` did. */
static int same_page(fz_context *ctx, pdf_obj *old, pdf_obj *new) {
    static const char *const others[] = { "Annots", "Metadata", "PieceInfo", "LastModified", "Thumb", "Tabs", "B", NULL };
    for (int pass = 0; pass < 2; pass++) {
        pdf_obj *a = pass ? new : old, *b = pass ? old : new;
        for (int i = 0, n = pdf_dict_len(ctx, a); i < n; i++) {
            pdf_obj *key = pdf_dict_get_key(ctx, a, i);
            int skip = 0;
            for (int k = 0; others[k] && !skip; k++) skip = strcmp(pdf_to_name(ctx, key), others[k]) == 0;
            if (!skip && !same_value(ctx, pdf_dict_get_val(ctx, a, i), pdf_dict_get(ctx, b, key))) return 0;
        }
    }
    return 1;
}

/* `new` is `old`, or a dictionary (resources the pages share with the form) with only fonts added,
   which filling in a field can do. */
static int same_but_for_added_fonts(fz_context *ctx, pdf_document *doc, pdf_obj *old, pdf_obj *new, int version) {
    if (!old || !new || pdf_is_stream(ctx, old) || pdf_is_stream(ctx, new)) return 0;
    if (!pdf_is_dict(ctx, old) || !pdf_is_dict(ctx, new)) return same_value(ctx, old, new);
    for (int i = 0, n = pdf_dict_len(ctx, old); i < n; i++) {
        pdf_obj *key = pdf_dict_get_key(ctx, old, i), *a = pdf_dict_get_val(ctx, old, i), *b = pdf_dict_get(ctx, new, key);
        if (same_value(ctx, a, b)) continue;
        if (!pdf_name_eq(ctx, key, PDF_NAME(Font)) || pdf_is_indirect(ctx, a) || pdf_is_indirect(ctx, b) || !same_but_for_added_fonts(ctx, doc, a, b, version)) return 0;
    }
    for (int i = 0, n = pdf_dict_len(ctx, new); i < n; i++) {
        pdf_obj *key = pdf_dict_get_key(ctx, new, i), *value = pdf_dict_get_val(ctx, new, i);
        if (pdf_dict_get(ctx, old, key) || pdf_name_eq(ctx, key, PDF_NAME(Font))) continue;
        pdf_obj *font = pdf_is_indirect(ctx, value) ? object_in_version(ctx, doc, pdf_to_num(ctx, value), version) : pdf_keep_obj(ctx, value);
        int is_font = pdf_name_eq(ctx, pdf_dict_get(ctx, font, PDF_NAME(Type)), PDF_NAME(Font));
        pdf_drop_obj(ctx, font);
        if (!is_font) return 0;
    }
    return 1;
}

/* Whether the pages still draw, after save `version`, what they did before it: the same pages, and
   nothing they draw changed, or made where it was missing. Fields and comments on them aside. */
static int version_kept_pages(fz_context *ctx, pdf_document *doc, int version) {
    if (version < 0 || version + 1 >= doc->num_xref_sections) return 0;
    pdf_xref *xref = &doc->xref_sections[version];
    shown_objects shown = { NULL, NULL, pdf_xref_len(ctx, doc), 0 };
    pdf_obj *old = NULL, *new = NULL;
    int ok = 1;
    fz_var(shown);
    fz_var(old);
    fz_var(new);
    fz_var(ok);
    fz_try(ctx) {
        int root = pdf_to_num(ctx, pdf_dict_get(ctx, xref->trailer, PDF_NAME(Root)));
        ok = root > 0 && root == pdf_to_num(ctx, pdf_dict_get(ctx, doc->xref_sections[version + 1].trailer, PDF_NAME(Root)));
        if (ok) {
            old = object_in_version(ctx, doc, root, version + 1);
            new = object_in_version(ctx, doc, root, version);
            ok = pdf_is_dict(ctx, old) && pdf_is_dict(ctx, new)
                && same_value(ctx, pdf_dict_get(ctx, old, PDF_NAME(Pages)), pdf_dict_get(ctx, new, PDF_NAME(Pages)))
                && same_value(ctx, pdf_dict_get(ctx, old, PDF_NAME(OCProperties)), pdf_dict_get(ctx, new, PDF_NAME(OCProperties)));
        }
        if (ok) {
            shown.marks = fz_calloc(ctx, shown.count, 1);
            // Each object is marked at most twice: as shown, then as a page.
            shown.pending = fz_calloc(ctx, 2 * (size_t)shown.count, sizeof *shown.pending);
            mark_shown(ctx, &shown, pdf_dict_get(ctx, old, PDF_NAME(Pages)), SHOWN_PAGE, 0);
            mark_shown(ctx, &shown, pdf_dict_get(ctx, old, PDF_NAME(OCProperties)), SHOWN, 0);
            while (shown.pending_count > 0) {
                int num = shown.pending[--shown.pending_count];
                pdf_drop_obj(ctx, old);
                old = NULL;
                old = object_in_version(ctx, doc, num, version + 1);
                // A page's other values are drawn; only its /Kids are pages.
                if (old) mark_shown(ctx, &shown, old, shown.marks[num], 0);
            }
        }
        for (pdf_xref_subsec *sub = xref->subsec; sub && ok; sub = sub->next) {
            for (int i = 0; i < sub->len && ok; i++) {
                int num = sub->start + i, type = sub->table[i].type;
                if (num <= 0 || num >= shown.count || type == 0 || !shown.marks[num]) continue;
                pdf_drop_obj(ctx, old); old = NULL;
                pdf_drop_obj(ctx, new); new = NULL;
                old = object_in_version(ctx, doc, num, version + 1);
                new = type == 'f' ? NULL : object_in_version(ctx, doc, num, version);
                if (!old && !new) continue;
                if (!old || !new) ok = 0;
                else if (shown.marks[num] == SHOWN_PAGE && pdf_is_dict(ctx, old) && pdf_is_dict(ctx, new)) ok = same_page(ctx, old, new);
                else ok = same_but_for_added_fonts(ctx, doc, old, new, version);
            }
        }
    } fz_always(ctx) {
        pdf_drop_obj(ctx, old);
        pdf_drop_obj(ctx, new);
        fz_free(ctx, shown.marks);
        fz_free(ctx, shown.pending);
    } fz_catch(ctx) {
        fz_report_error(ctx);
        ok = 0;
    }
    return ok;
}

/* The save that made a signature of the file's first `signed_end` bytes: the latest whose
   cross-reference table is in them. Not the one its field is from, as `pdf_find_version_for_obj`
   says: a later save can write that again. */
static int version_signed(fz_context *ctx, pdf_document *doc, int64_t signed_end) {
    int v = pdf_count_unsaved_versions(ctx, doc);
    int64_t offset = doc->startxref;
    while (offset >= signed_end && v + 1 < doc->num_xref_sections) {
        offset = pdf_dict_get_int64(ctx, doc->xref_sections[v].trailer, PDF_NAME(Prev));
        v++;
    }
    return v;
}

/* Whether every save after the signature was one MuPDF accepted (before the one `broken` saves
   ago that it didn't) or one that changed only comments, added only signatures and filled in
   only fields it doesn't lock. */
static int later_changes_only_what_is_allowed(fz_context *ctx, pdf_document *doc, pdf_obj *field, int broken, pdf_locked_fields *locks, later_change_kinds *kinds) {
    int signed_in = pdf_find_version_for_obj(ctx, doc, field);
    int unsaved = pdf_count_unsaved_versions(ctx, doc);
    for (int v = signed_in - 1; v >= unsaved; v--) {
        if (v - unsaved >= broken) continue;  // MuPDF passed it
        if (!version_changed_only_what_is_allowed(ctx, doc, v, locks, kinds)) return 0;
    }
    return 1;
}

// Adds the signed signature fields under `field` (a field and its kids) to `out`.
static void add_signatures(fz_context *ctx, pdf_document *doc, pdf_obj *field, int depth, int *out, int capacity, int *count) {
    if (depth > 32 || !pdf_is_dict(ctx, field) || pdf_mark_obj(ctx, field)) return;
    fz_try(ctx) {
        pdf_obj *kids = pdf_dict_get(ctx, field, PDF_NAME(Kids));
        int n = pdf_array_len(ctx, kids);
        // A field with a name of its own among its kids is a field; without, a widget of this one.
        int has_child_fields = 0;
        for (int i = 0; i < n && !has_child_fields; i++)
            has_child_fields = pdf_dict_get(ctx, pdf_array_get(ctx, kids, i), PDF_NAME(T)) != NULL;
        if (has_child_fields) {
            for (int i = 0; i < n; i++)
                add_signatures(ctx, doc, pdf_array_get(ctx, kids, i), depth + 1, out, capacity, count);
        } else if (pdf_name_eq(ctx, pdf_dict_get_inheritable(ctx, field, PDF_NAME(FT)), PDF_NAME(Sig))
                   && pdf_signature_is_signed(ctx, doc, field)) {
            pdf_obj *widget = n > 0 ? pdf_array_get(ctx, kids, 0) : field;
            if (out && *count < capacity) out[*count] = pdf_to_num(ctx, widget);
            (*count)++;
        }
    } fz_always(ctx) {
        pdf_unmark_obj(ctx, field);
    } fz_catch(ctx) {
        fz_rethrow(ctx);
    }
}

int mupdf_pdf_list_signatures(fz_context *ctx, fz_document *doc, int *out, int capacity) {
    if (!ctx || !doc) return -1;
    int count = 0;
    fz_var(count);
    fz_try(ctx) {
        pdf_document *pdoc = pdf_document_from_fz_document(ctx, doc);
        if (pdoc) {
            pdf_obj *fields = pdf_dict_getp(ctx, pdf_trailer(ctx, pdoc), "Root/AcroForm/Fields");
            for (int i = 0, n = pdf_array_len(ctx, fields); i < n; i++)
                add_signatures(ctx, pdoc, pdf_array_get(ctx, fields, i), 0, out, capacity, &count);
        }
    } fz_catch(ctx) {
        fz_report_error(ctx);
        return -1;
    }
    return count;
}

int mupdf_pdf_signature_data(fz_context *ctx, fz_document *doc, int objnum, mupdf_signature_data *out, const char **out_error) {
    if (!ctx || !doc || !out) return -1;
    memset(out, 0, sizeof *out);
    pdf_obj *field = NULL;
    fz_range *ranges = NULL;
    char *name = NULL;
    pdf_locked_fields *locks = NULL;
    fz_var(field);
    fz_var(ranges);
    fz_var(name);
    fz_var(locks);
    fz_try(ctx) {
        pdf_document *pdoc = pdf_document_from_fz_document(ctx, doc);
        if (!pdoc) fz_throw(ctx, FZ_ERROR_ARGUMENT, "Document is not a PDF");
        field = pdf_new_indirect(ctx, pdoc, objnum, 0);
        if (!pdf_signature_is_signed(ctx, pdoc, field)) fz_throw(ctx, FZ_ERROR_ARGUMENT, "Not a signed signature field");
        pdf_obj *sig = pdf_dict_get_inheritable(ctx, field, PDF_NAME(V));
        copy_text(out->subfilter, sizeof out->subfilter, pdf_to_name(ctx, pdf_dict_get(ctx, sig, PDF_NAME(SubFilter))));
        int n = pdf_signature_byte_range(ctx, pdoc, field, NULL);
        if (n > 0) {
            ranges = fz_malloc_array(ctx, n, fz_range);
            pdf_signature_byte_range(ctx, pdoc, field, ranges);
            out->range_count = n < MUPDF_SIGNATURE_MAX_RANGES ? n : MUPDF_SIGNATURE_MAX_RANGES;
            for (int i = 0; i < out->range_count; i++) {
                out->range_offset[i] = ranges[i].offset;
                out->range_length[i] = (int64_t)ranges[i].length;
            }
            out->has_more_ranges = n > MUPDF_SIGNATURE_MAX_RANGES;
        }
        char *contents = NULL;
        out->contents_length = pdf_signature_contents(ctx, pdoc, field, &contents);
        out->contents = (unsigned char *)contents;
        copy_text(out->signer, sizeof out->signer, pdf_dict_get_text_string(ctx, sig, PDF_NAME(Name)));
        copy_text(out->reason, sizeof out->reason, pdf_dict_get_text_string(ctx, sig, PDF_NAME(Reason)));
        copy_text(out->location, sizeof out->location, pdf_dict_get_text_string(ctx, sig, PDF_NAME(Location)));
        name = pdf_load_field_name(ctx, field);
        copy_text(out->field_name, sizeof out->field_name, name);
        out->page = -1;
        pdf_obj *page_obj = pdf_dict_get(ctx, field, PDF_NAME(P));
        if (page_obj) {
            fz_try(ctx) {
                out->page = pdf_lookup_page_number(ctx, pdoc, page_obj);
                if (out->page >= 0) {
                    fz_matrix ctm;
                    pdf_page_obj_transform(ctx, page_obj, NULL, &ctm);
                    fz_rect r = fz_transform_rect(pdf_dict_get_rect(ctx, field, PDF_NAME(Rect)), ctm);
                    out->x0 = r.x0; out->y0 = r.y0; out->x1 = r.x1; out->y1 = r.y1;
                }
            } fz_catch(ctx) {
                fz_report_error(ctx);
                out->page = -1;
            }
        }
        out->later_changes = -2;
        fz_try(ctx) {
            // A repaired file has lost which save made what.
            if (pdoc->repair_attempted) fz_throw(ctx, FZ_ERROR_FORMAT, "can't tell the saves of a repaired file apart");
            out->later_changes = pdf_validate_signature(ctx, pdoc, field);
            int64_t signed_end = 0;
            for (int i = 0; i < n; i++)
                if (ranges[i].offset + (int64_t)ranges[i].length > signed_end) signed_end = ranges[i].offset + (int64_t)ranges[i].length;
            int signed_in = version_signed(ctx, pdoc, signed_end);
            // What it locked when it was made, whatever a later save says.
            int base = pdoc->xref_base;
            pdoc->xref_base = signed_in;
            fz_try(ctx)
                locks = pdf_find_locked_fields_for_sig(ctx, pdoc, field);
            fz_always(ctx)
                pdoc->xref_base = base;
            fz_catch(ctx)
                fz_rethrow(ctx);
            int level = certification_level(ctx, sig);
            // Signatures can be added unless a certification allows no changes; comments only if
            // it allows them, and no field lock says otherwise.
            if (out->later_changes > 0 && level != 1) {
                later_change_kinds kinds = { 0, 0, 0 };
                int comments_allowed = level != 2 && !pdf_dict_get(ctx, sig, PDF_NAME(Lock)) && !pdf_dict_get(ctx, field, PDF_NAME(Lock));
                if (later_changes_only_what_is_allowed(ctx, pdoc, field, out->later_changes, locks, &kinds) && (comments_allowed || !kinds.comments)) {
                    out->later_changes_only_comments = kinds.comments;
                    out->later_changes_added_signatures = kinds.signatures;
                    out->later_changes_allowed = 1;
                }
            }
            int unsaved = pdf_count_unsaved_versions(ctx, pdoc), field_from = pdf_find_version_for_obj(ctx, pdoc, field);
            for (int v = signed_in - 1; v >= unsaved; v--) {
                later_change_kinds kinds = { 0, 0, 0 };
                // MuPDF looked only at saves after the one the field is from.
                if (version_kept_pages(ctx, pdoc, v) && (v < field_from || version_changed_only_what_is_allowed(ctx, pdoc, v, locks, &kinds))) continue;
                out->later_changes = v - unsaved + 1;
                out->later_changes_allowed = out->later_changes_only_comments = out->later_changes_added_signatures = 0;
                break;
            }
        } fz_catch(ctx) {
            fz_report_error(ctx);
        }
    } fz_always(ctx) {
        fz_free(ctx, ranges);
        fz_free(ctx, name);
        pdf_drop_locked_fields(ctx, locks);
        pdf_drop_obj(ctx, field);
    } fz_catch(ctx) {
        if (out->contents) { fz_free(ctx, out->contents); out->contents = NULL; }
        if (out_error) *out_error = fz_caught_message(ctx);
        return -1;
    }
    return 0;
}

void mupdf_pdf_free_signature_data(fz_context *ctx, mupdf_signature_data *data) {
    if (ctx && data && data->contents) {
        fz_free(ctx, data->contents);
        data->contents = NULL;
    }
}

