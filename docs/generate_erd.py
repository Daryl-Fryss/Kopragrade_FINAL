"""Draws docs/erd.png from the real schema (no external Graphviz needed).

Run from the repository root:
    python docs/generate_erd.py
"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent
W, H = 1900, 1250
BG = "#F7F4EC"
INK = "#1E2A22"
MUTED = "#5E6B61"
GREEN = "#1F5D3A"
GREEN_DARK = "#143D27"
TINT = "#E4EFE5"
LINE = "#8AA694"
WHITE = "#FFFFFF"
AMBER = "#B7791F"

FONT_REG = "C:/Windows/Fonts/segoeui.ttf"
FONT_BOLD = "C:/Windows/Fonts/seguisb.ttf"


def font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(FONT_BOLD if bold else FONT_REG, size)


TITLE = font(42, True)
SUB = font(20)
HEAD = font(23, True)
CELL = font(17)
SMALL = font(14)
LABEL = font(15, True)


class Entity:
    def __init__(self, name, x, y, width, rows, accent=GREEN):
        self.name = name
        self.x, self.y, self.w = x, y, width
        self.rows = rows
        self.accent = accent
        self.h = 54 + len(rows) * 29 + 16

    @property
    def right(self):
        return self.x + self.w

    @property
    def bottom(self):
        return self.y + self.h

    def draw(self, draw: ImageDraw.ImageDraw):
        draw.rounded_rectangle(
            (self.x, self.y, self.right, self.bottom), radius=14, fill=WHITE, outline=self.accent, width=2
        )
        draw.rounded_rectangle(
            (self.x, self.y, self.right, self.y + 54),
            radius=14,
            fill=self.accent,
            outline=self.accent,
        )
        draw.rectangle((self.x, self.y + 38, self.right, self.y + 54), fill=self.accent)
        draw.text((self.x + 18, self.y + 14), self.name, font=HEAD, fill=WHITE)

        for i, (column, kind, typ) in enumerate(self.rows):
            top = self.y + 54 + i * 29
            if i % 2 == 0:
                draw.rectangle((self.x + 2, top, self.right - 2, top + 29), fill="#FBFCFA")
            text_x = self.x + 18
            if kind:
                badge = kind
                bw = 38 if kind == "PK" else 36
                draw.rounded_rectangle(
                    (text_x, top + 6, text_x + bw, top + 23), radius=5,
                    fill=GREEN_DARK if kind == "PK" else "#F3E7CC",
                )
                draw.text(
                    (text_x + 6, top + 6), badge,
                    font=font(12, True), fill=WHITE if kind == "PK" else AMBER,
                )
                text_x += bw + 10
            draw.text((text_x, top + 5), column, font=CELL, fill=INK)
            tw = draw.textlength(typ, font=SMALL)
            draw.text((self.right - 18 - tw, top + 7), typ, font=SMALL, fill=MUTED)

        draw.text((self.x, self.bottom + 8), self.name.replace("kopragrade.", ""), font=SMALL, fill=MUTED)


def line(draw, points, color=GREEN, width=3):
    draw.line(points, fill=color, width=width, joint="curve")


def end_ticks(draw, x, y, direction, color=GREEN):
    """Small crow's-foot style ticks at the child end of a relationship."""
    if direction == "right":
        line(draw, [(x - 12, y - 9), (x, y), (x - 12, y + 9)], color=color, width=2)
    elif direction == "left":
        line(draw, [(x + 12, y - 9), (x, y), (x + 12, y + 9)], color=color, width=2)
    elif direction == "up":
        line(draw, [(x - 9, y + 12), (x, y), (x + 9, y + 12)], color=color, width=2)
    elif direction == "down":
        line(draw, [(x - 9, y - 12), (x, y), (x + 9, y - 12)], color=color, width=2)


def label(draw, text, x, y, anchor="lm"):
    box = draw.textbbox((0, 0), text, font=LABEL)
    w, h = box[2] - box[0], box[3] - box[1]
    if anchor == "lm":
        rect = (x, y - h / 2 - 3, x + w + 12, y + h / 2 + 5)
        tx = x + 6
    else:
        rect = (x - w - 12, y - h / 2 - 3, x, y + h / 2 + 5)
        tx = x - w - 6
    draw.rounded_rectangle(rect, radius=6, fill=BG, outline=LINE, width=1)
    draw.text((tx, y - h / 2 - 1), text, font=LABEL, fill=GREEN_DARK)


def main():
    image = Image.new("RGB", (W, H), BG)
    draw = ImageDraw.Draw(image)

    draw.text((60, 38), "KopraGrade — Entity Relationship Diagram", font=TITLE, fill=GREEN_DARK)
    draw.text(
        (62, 92),
        "PostgreSQL schema kopragrade  •  6 base tables  •  3 official quality classes  •  no recommendations table",
        font=SUB,
        fill=MUTED,
    )

    users = Entity("users", 60, 150, 440, [
        ("user_id", "PK", "integer"),
        ("username", "", "varchar(50)"),
        ("password", "", "varchar(255)"),
        ("name", "", "varchar(100)"),
        ("email", "", "varchar(255)"),
        ("role", "", "varchar(10)"),
        ("contact", "", "varchar(50)"),
        ("token_version", "", "integer"),
        ("reset_token_hash", "", "varchar(64)"),
        ("reset_token_expires", "", "timestamp"),
    ])
    samples = Entity("copra_samples", 720, 150, 420, [
        ("sample_id", "PK", "integer"),
        ("user_id", "FK", "integer"),
        ("sample_code", "", "varchar(30)"),
        ("date_collected", "", "date"),
    ])
    images = Entity("copra_images", 1320, 150, 420, [
        ("image_id", "PK", "integer"),
        ("sample_id", "FK", "integer"),
        ("image_path", "", "varchar(255)"),
        ("data", "", "bytea"),
    ])
    access = Entity("access_requests", 60, 660, 440, [
        ("request_id", "PK", "integer"),
        ("farmer_id", "FK", "integer"),
        ("buyer_id", "FK", "integer"),
        ("status", "", "varchar(10)"),
        ("message", "", "varchar(255)"),
        ("requested_at", "", "timestamp"),
        ("responded_at", "", "timestamp"),
        ("uq farmer+buyer", "", "unique"),
    ])
    results = Entity("classification_results", 720, 660, 440, [
        ("result_id", "PK", "integer"),
        ("image_id", "FK", "integer"),
        ("quality_class_id", "FK", "integer"),
        ("confidence_score", "", "numeric(5,2)"),
        ("classified_at", "", "timestamp"),
    ])
    quality = Entity("quality_classes", 1320, 660, 420, [
        ("quality_class_id", "PK", "integer"),
        ("class_name", "", "varchar(50)"),
        ("description", "", "text"),
    ])

    for entity in (users, samples, images, access, results, quality):
        entity.draw(draw)

    # users 1 --- N copra_samples
    line(draw, [(users.right, 230), (samples.x, 230)])
    end_ticks(draw, samples.x, 230, "right")
    label(draw, "1:N  user_id", users.right + 40, 214)

    # copra_samples 1 --- N copra_images
    line(draw, [(samples.right, 230), (images.x, 230)])
    end_ticks(draw, images.x, 230, "right")
    label(draw, "1:N  sample_id", samples.right + 34, 214)

    # copra_images 1 --- N classification_results
    line(draw, [(images.x + 120, images.bottom), (results.x + 330, results.y)])
    end_ticks(draw, results.x + 330, results.y, "down")
    label(draw, "1:N  image_id", 1160, 430)

    # quality_classes 1 --- N classification_results
    line(draw, [(quality.x, 730), (results.right, 730)])
    end_ticks(draw, results.right, 730, "left")
    label(draw, "1:N  quality_class_id", results.right + 40, 714)

    # users 1 --- N access_requests (two FKs)
    line(draw, [(users.x + 220, users.bottom), (access.x + 220, access.y)])
    end_ticks(draw, access.x + 220, access.y, "down")
    label(draw, "1:N  farmer_id / buyer_id", users.x + 240, 585)

    draw.text(
        (60, H - 62),
        "Relationship rules: users.role is farmer or buyer; access_requests.status is pending / approved / rejected / revoked; "
        "only approved grants a buyer access.",
        font=SMALL,
        fill=MUTED,
    )
    draw.text(
        (60, H - 36),
        "copra_images.data keeps the downscaled JPEG so a photo survives a stateless host. "
        "The recommendation text is generated by FastAPI and is deliberately not stored.",
        font=SMALL,
        fill=MUTED,
    )

    out = ROOT / "erd.png"
    image.save(out, "PNG")
    print(f"wrote {out} ({out.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
