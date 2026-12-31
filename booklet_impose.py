#!/usr/bin/env python3
"""Prepare normal, manual-duplex, or booklet PDF passes."""
import sys
import re
from pypdf import PdfReader, PdfWriter, Transformation


def parse_pages(spec, total):
    if spec.strip().lower() == "all":
        return list(range(total))
    selected, seen = [], set()
    for part in spec.split(","):
        part = part.strip()
        if not part:
            raise ValueError("Empty item in page selection.")
        match = re.fullmatch(r"(\d+)(?:\s*-\s*(\d+))?", part)
        if not match:
            raise ValueError(f"Invalid page selection: {part}")
        start, end = int(match.group(1)), int(match.group(2) or match.group(1))
        if start < 1 or end < start or end > total:
            raise ValueError(f"Invalid range {part}. Document has {total} pages.")
        for number in range(start, end + 1):
            if number in seen:
                raise ValueError(f"Page {number} was selected more than once.")
            seen.add(number)
            selected.append(number - 1)
    if not selected:
        raise ValueError("No pages selected.")
    return selected


def write_sequence(reader, indices, path):
    writer = PdfWriter()
    for index in indices:
        writer.add_page(reader.pages[index])
    with open(path, "wb") as f:
        writer.write(f)


def booklet(reader, selected, front_path, back_path):
    selected = list(selected)
    original_count = len(selected)
    while len(selected) % 4:
        selected.append(None)
    count = len(selected)
    sheets = count // 4
    width, height = 841.8898, 595.2756
    half_width = width / 2
    front_writer, back_writer = PdfWriter(), PdfWriter()

    def add_side(writer, left_index, right_index):
        output = writer.add_blank_page(width=width, height=height)
        for index, x in ((left_index, 0), (right_index, half_width)):
            if index is None:
                continue
            # Clone before applying rotation so the source reader is not mutated.
            from copy import copy
            source = copy(reader.pages[index])
            source.transfer_rotation_to_content()
            sw, sh = float(source.mediabox.width), float(source.mediabox.height)
            if sw <= 0 or sh <= 0:
                raise ValueError("A source page has invalid dimensions.")
            scale = min(half_width / sw, height / sh)
            x_offset = x + (half_width - sw * scale) / 2
            y_offset = (height - sh * scale) / 2
            transform = Transformation().scale(scale).translate(x_offset, y_offset)
            output.merge_transformed_page(source, transform, over=True)

    for i in range(sheets):
        add_side(front_writer, selected[count - 1 - 2 * i], selected[2 * i])
        add_side(back_writer, selected[2 * i + 1], selected[count - 2 - 2 * i])
    with open(front_path, "wb") as f:
        front_writer.write(f)
    with open(back_path, "wb") as f:
        back_writer.write(f)
    return original_count, count - original_count, sheets


def main():
    # Backward compatible with the original: input pages front.pdf back.pdf
    if len(sys.argv) == 5:
        mode = "booklet"
        input_path, spec, front_path, back_path = sys.argv[1:]
    elif len(sys.argv) == 6:
        mode, input_path, spec, front_path, back_path = sys.argv[1:]
    else:
        print("Usage: booklet_impose.py [normal|manual|booklet] input.pdf pages front.pdf back.pdf", file=sys.stderr)
        return 2
    try:
        if mode not in ("normal", "manual", "booklet"):
            raise ValueError(f"Unknown printing mode: {mode}")
        reader = PdfReader(input_path)
        if reader.is_encrypted and reader.decrypt("") == 0:
            raise ValueError("PDF is password-protected.")
        total = len(reader.pages)
        if total <= 0:
            raise ValueError("The PDF contains no pages.")
        selected = parse_pages(spec, total)
        if mode == "booklet":
            original, padding, sheets = booklet(reader, selected, front_path, back_path)
            print(f"Selected pages: {original}\nPadding pages added: {padding}\nSheets per copy: {sheets}")
        elif mode == "normal":
            write_sequence(reader, selected, front_path)
            try:
                import os
                os.unlink(back_path)
            except FileNotFoundError:
                pass
            print(f"Selected pages: {len(selected)}\nSheets per copy: {len(selected)}")
        else:
            # Fronts are odd-numbered source pages. Reverse the evens for the
            # back pass so a normally stacked output can be re-fed as a set.
            front = selected[0::2]
            back = list(reversed(selected[1::2]))
            write_sequence(reader, front, front_path)
            if back:
                write_sequence(reader, back, back_path)
            else:
                try:
                    import os
                    os.unlink(back_path)
                except FileNotFoundError:
                    pass
            print(f"Front pages: {len(front)}\nBack pages: {len(back)}")
        return 0
    except Exception as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1

if __name__ == "__main__":
    sys.exit(main())
