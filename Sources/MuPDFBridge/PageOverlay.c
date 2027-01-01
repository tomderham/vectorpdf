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

// Two versions of a page drawn over each other, for Compare Documents: what's in both in grey,
// what's only in the original in red and only in the revision in green.

#include "MuPDFBridge.h"
#include <stdlib.h>
#include <string.h>

/* How dark each pixel is: 0 for white, 255 for black. */
static void ink_row(const unsigned char *in, int width, int components, unsigned char *out) {
    for (int x = 0; x < width; x++, in += components)
        out[x] = (unsigned char)(255 - ((in[0] * 77 + in[1] * 151 + in[2] * 28) >> 8));
}

/* The darkest of each pixel and the eight around it, from the rows above, at and below it. */
static void darkest_near(const unsigned char *above, const unsigned char *at, const unsigned char *below, int width,
                         unsigned char *column, unsigned char *out) {
    for (int x = 0; x < width; x++) {
        unsigned char v = above[x] > at[x] ? above[x] : at[x];
        column[x + 1] = v > below[x] ? v : below[x];
    }
    column[0] = column[1];
    column[width + 1] = column[width];
    for (int x = 0; x < width; x++) {
        unsigned char v = column[x] > column[x + 1] ? column[x] : column[x + 1];
        out[x] = v > column[x + 2] ? v : column[x + 2];
    }
}

/* How strongly to colour ink that `only` is in one page, out of all the ink there. A thin line covers
 * part of a pixel, so it'd be too pale to notice when zoomed out; it's made stronger, but less so where
 * the other page has some ink too, which can be the same line falling differently on the pixels. */
static int strengthened(int only, int all) {
    if (only <= 0) return 0;
    int strong = 255 - (255 - only) * (255 - only) / 255;
    return only + (strong - only) * only / all * only / all;
}

int vp_overlay_pages(const unsigned char *original, int original_stride, int original_components,
                     const unsigned char *revised, int revised_stride, int revised_components,
                     int width, int height, unsigned char *out, int out_stride) {
    static const int only_original[3] = { 224, 36, 36 }, only_revised[3] = { 0, 150, 60 }, both = 130;
    if (!original || !revised || !out || width <= 0 || height <= 0 || original_components < 3 || revised_components < 3) return -1;
    size_t w = (size_t)width;
    // Three rows of each page's ink, a column of maxima, and each page's darkest nearby.
    unsigned char *buffer = malloc(6 * w + (w + 2) + 2 * w);
    if (!buffer) return -1;
    unsigned char *o[3], *r[3];
    for (int i = 0; i < 3; i++) { o[i] = buffer + (size_t)i * w; r[i] = buffer + (size_t)(3 + i) * w; }
    unsigned char *column = buffer + 6 * w, *near_o = column + w + 2, *near_r = near_o + w;
    ink_row(original, width, original_components, o[1]);
    ink_row(revised, width, revised_components, r[1]);
    memcpy(o[0], o[1], w);
    memcpy(r[0], r[1], w);
    for (int y = 0; y < height; y++) {
        int next = y + 1 < height ? y + 1 : y;
        ink_row(original + (size_t)next * (size_t)original_stride, width, original_components, o[2]);
        ink_row(revised + (size_t)next * (size_t)revised_stride, width, revised_components, r[2]);
        darkest_near(o[0], o[1], o[2], width, column, near_o);
        darkest_near(r[0], r[1], r[2], width, column, near_r);
        unsigned char *p = out + (size_t)y * (size_t)out_stride;
        for (int x = 0; x < width; x++, p += 4) {
            int a = o[1][x], b = r[1][x];
            // Something a pixel away in the other page is the same thing: lines drawn at a fraction
            // of a pixel's difference would have coloured edges.
            int only_a = a > near_r[x] ? a - near_r[x] : 0, only_b = b > near_o[x] ? b - near_o[x] : 0;
            int same_a = a - only_a, same_b = b - only_b, same = same_a > same_b ? same_a : same_b;
            only_a = strengthened(only_a, a);
            only_b = strengthened(only_b, b);
            for (int c = 0; c < 3; c++) {
                int v = 255 - (only_a * (255 - only_original[c]) + only_b * (255 - only_revised[c]) + same * (255 - both)) / 255;
                p[c] = (unsigned char)(v < 0 ? 0 : v);
            }
            p[3] = 255;
        }
        unsigned char *t = o[0]; o[0] = o[1]; o[1] = o[2]; o[2] = t;
        t = r[0]; r[0] = r[1]; r[1] = r[2]; r[2] = t;
    }
    free(buffer);
    return 0;
}

int vp_ink_profiles(const unsigned char *pixels, int stride, int components, int width, int height, float *columns, float *rows) {
    if (!pixels || !columns || !rows || width <= 0 || height <= 0 || components < 3) return -1;
    unsigned char *ink = malloc((size_t)width);
    if (!ink) return -1;
    memset(columns, 0, sizeof(float) * (size_t)width);
    for (int y = 0; y < height; y++) {
        ink_row(pixels + (size_t)y * (size_t)stride, width, components, ink);
        long sum = 0;
        for (int x = 0; x < width; x++) { sum += ink[x]; columns[x] += ink[x]; }
        rows[y] = (float)sum;
    }
    free(ink);
    return 0;
}

int vp_overlay_count_colored(const unsigned char *pixels, int stride, int width, int height, const int *left_out, int left_out_count, int *count_in, int *count_out) {
    if (!pixels || !count_in || !count_out || width <= 0 || height <= 0) return -1;
    *count_in = *count_out = 0;
    // Colored, 1, and where it's left out, 2.
    unsigned char *marks = calloc((size_t)width, (size_t)height);
    if (!marks) return -1;
    for (int y = 0; y < height; y++) {
        const unsigned char *p = pixels + (size_t)y * (size_t)stride;
        unsigned char *m = marks + (size_t)y * (size_t)width;
        for (int x = 0; x < width; x++, p += 4) m[x] = abs(p[0] - p[1]) > 60;
    }
    for (int i = 0; i < left_out_count; i++) {
        const int *r = left_out + 4 * i;
        for (int y = r[1] < 0 ? 0 : r[1]; y < r[3] && y < height; y++)
            for (int x = r[0] < 0 ? 0 : r[0]; x < r[2] && x < width; x++) marks[(size_t)y * (size_t)width + (size_t)x] |= 2;
    }
    // A pixel on its own is where the same line falls differently on the pixels of each page.
    for (int y = 1; y < height - 1; y++) {
        const unsigned char *m = marks + (size_t)y * (size_t)width;
        for (int x = 1; x < width - 1; x++) {
            if (!(m[x] & 1)) continue;
            int near = 0;
            for (int dy = -1; dy <= 1; dy++)
                for (int dx = -1; dx <= 1; dx++) near += m[x + dx + dy * width] & 1;
            if (near < 3) continue;
            if (m[x] & 2) ++*count_in; else ++*count_out;
        }
    }
    free(marks);
    return 0;
}
