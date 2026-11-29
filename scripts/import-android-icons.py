#!/usr/bin/env python3
"""Android 앱의 아이콘 리소스를 ManyakDesignSystem의 Asset Catalog로 옮깁니다.

Vector Drawable(XML)은 SVG로 바꿔 벡터 그대로 두고 PNG는 그대로 복사합니다.
리소스는 작업 폴더가 아니라 지정한 Git 커밋에서 읽으므로 Android 체크아웃 상태와 관계없이
같은 결과가 나옵니다. 실행이 끝나면 카탈로그의 모든 이미지 세트로 ManyakIcon.swift를 다시 씁니다.

    scripts/import-android-icons.py --android ../manyak-android --ref ccc93f77 \\
        core/designsystem/src/main/res/drawable \\
        core/designsystem/src/main/res/drawable-nodpi/if_credit_mark.png

인자로 파일이나 폴더를 줍니다. 폴더는 바로 아래의 `ic_*.xml`과 PNG를 모두 옮깁니다.
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CATALOG = ROOT / "Core/ManyakDesignSystem/Resources/Icons.xcassets"
SWIFT_OUTPUT = ROOT / "Core/ManyakDesignSystem/Theme/ManyakIcon.swift"

ANDROID = "{http://schemas.android.com/apk/res/android}"
TRANSPARENT = "@android:color/transparent"

# 쓰는 쪽 색으로 칠하지 않고 원본 색을 유지하는 자산입니다. 제공자 로고는 브랜드 가이드가 색을
# 고정하고, 마냑 로고와 ORIGINAL 태그는 여러 색이거나 브랜드 색으로 고정된 그래픽입니다.
# PNG는 항상 원본 색입니다.
ORIGINAL_RENDERING = {
    "ic_logo_google",
    "ic_logo_kakao",
    "ic_logo_manyak",
    "ic_story_original_tag",
}


def git_show(repo: Path, ref: str, path: str) -> bytes:
    return subprocess.run(
        ["git", "-C", str(repo), "show", f"{ref}:{path}"],
        check=True,
        capture_output=True,
    ).stdout


def list_sources(repo: Path, ref: str, path: str) -> list[str]:
    kind = subprocess.run(
        ["git", "-C", str(repo), "cat-file", "-t", f"{ref}:{path}"],
        check=True,
        capture_output=True,
        text=True,
    ).stdout.strip()
    if kind == "blob":
        return [path]
    names = subprocess.run(
        ["git", "-C", str(repo), "ls-tree", "--name-only", f"{ref}:{path}"],
        check=True,
        capture_output=True,
        text=True,
    ).stdout.split()
    return [
        f"{path.rstrip('/')}/{name}"
        for name in sorted(names)
        if (name.startswith("ic_") and name.endswith(".xml")) or name.endswith(".png")
    ]


def number(value: float) -> str:
    text = f"{value:.6f}".rstrip("0").rstrip(".")
    return "0" if text in ("", "-0") else text


def dimension(value: str) -> str:
    return number(float(re.sub(r"(dp|dip|px)$", "", value)))


def color(value: str, alpha: float) -> tuple[str, float]:
    """`#RGB`, `#ARGB`, `#RRGGBB`, `#AARRGGBB`를 SVG 색과 불투명도로 바꿉니다."""
    if not value.startswith("#"):
        raise ValueError(f"색 리소스 참조는 지원하지 않습니다: {value}")
    digits = value[1:]
    if len(digits) in (3, 4):
        digits = "".join(c * 2 for c in digits)
    if len(digits) == 6:
        digits = "FF" + digits
    if len(digits) != 8:
        raise ValueError(f"알 수 없는 색 형식입니다: {value}")
    return f"#{digits[2:].upper()}", int(digits[:2], 16) / 255 * alpha


def group_transform(element: ET.Element) -> str | None:
    """Android 그룹 변환을 SVG transform으로 바꿉니다. 순서는 VectorDrawable과 같습니다."""

    def get(name: str, default: float) -> float:
        return float(element.get(ANDROID + name, default))

    pivot_x, pivot_y = get("pivotX", 0), get("pivotY", 0)
    translate_x, translate_y = get("translateX", 0), get("translateY", 0)
    rotation = get("rotation", 0)
    scale_x, scale_y = get("scaleX", 1), get("scaleY", 1)
    parts = []
    if translate_x + pivot_x or translate_y + pivot_y:
        parts.append(f"translate({number(translate_x + pivot_x)} {number(translate_y + pivot_y)})")
    if rotation:
        parts.append(f"rotate({number(rotation)})")
    if scale_x != 1 or scale_y != 1:
        parts.append(f"scale({number(scale_x)} {number(scale_y)})")
    if pivot_x or pivot_y:
        parts.append(f"translate({number(-pivot_x)} {number(-pivot_y)})")
    return " ".join(parts) or None


def convert_path(element: ET.Element) -> ET.Element:
    def get(name: str) -> str | None:
        value = element.get(ANDROID + name)
        return None if value == TRANSPARENT else value

    attributes = {"d": get("pathData") or ""}
    fill = get("fillColor")
    if fill:
        attributes["fill"], opacity = color(fill, float(get("fillAlpha") or 1))
        if opacity < 1:
            attributes["fill-opacity"] = number(opacity)
        if get("fillType") == "evenOdd":
            attributes["fill-rule"] = "evenodd"
    else:
        # VectorDrawable은 fillColor가 없으면 채우지 않지만 SVG는 검정으로 채웁니다.
        attributes["fill"] = "none"
    stroke = get("strokeColor")
    if stroke:
        attributes["stroke"], opacity = color(stroke, float(get("strokeAlpha") or 1))
        if opacity < 1:
            attributes["stroke-opacity"] = number(opacity)
        attributes["stroke-width"] = number(float(get("strokeWidth") or 0))
        if get("strokeLineCap"):
            attributes["stroke-linecap"] = get("strokeLineCap") or ""
        if get("strokeLineJoin"):
            attributes["stroke-linejoin"] = get("strokeLineJoin") or ""
        if get("strokeMiterLimit"):
            attributes["stroke-miterlimit"] = number(float(get("strokeMiterLimit") or 4))
    return ET.Element("path", attributes)


def convert_children(source: ET.Element, target: ET.Element, name: str) -> None:
    for child in source:
        if child.tag == "path":
            target.append(convert_path(child))
        elif child.tag == "group":
            group = ET.SubElement(target, "g")
            transform = group_transform(child)
            if transform:
                group.set("transform", transform)
            convert_children(child, group, name)
        elif child.tag == "clip-path":
            raise ValueError(f"{name}: clip-path는 아직 지원하지 않습니다")
        else:
            raise ValueError(f"{name}: 알 수 없는 요소 {child.tag}")


def vector_to_svg(data: bytes, name: str) -> bytes:
    vector = ET.fromstring(data)
    if vector.tag != "vector":
        raise ValueError(f"{name}: Vector Drawable이 아닙니다")
    svg = ET.Element(
        "svg",
        {
            "xmlns": "http://www.w3.org/2000/svg",
            "width": dimension(vector.get(ANDROID + "width", "24dp")),
            "height": dimension(vector.get(ANDROID + "height", "24dp")),
            "viewBox": "0 0 {} {}".format(
                number(float(vector.get(ANDROID + "viewportWidth", "24"))),
                number(float(vector.get(ANDROID + "viewportHeight", "24"))),
            ),
        },
    )
    convert_children(vector, svg, name)
    ET.indent(svg)
    return ET.tostring(svg, encoding="utf-8", xml_declaration=False) + b"\n"


def write_json(path: Path, value: dict) -> None:
    path.write_text(json.dumps(value, indent=2, ensure_ascii=False) + "\n")


def write_imageset(name: str, filename: str, data: bytes, vector: bool) -> None:
    folder = CATALOG / f"{name}.imageset"
    folder.mkdir(parents=True, exist_ok=True)
    for old in folder.iterdir():
        if old.name != "Contents.json" and old.name != filename:
            old.unlink()
    (folder / filename).write_bytes(data)
    properties: dict = {}
    if vector:
        properties["preserves-vector-representation"] = True
    intent = "template" if vector and name not in ORIGINAL_RENDERING else "original"
    properties["template-rendering-intent"] = intent
    write_json(
        folder / "Contents.json",
        {
            "images": [{"filename": filename, "idiom": "universal"}],
            "info": {"author": "xcode", "version": 1},
            "properties": properties,
        },
    )


def case_name(asset: str) -> str:
    words = re.sub(r"^ic_", "", asset).split("_")
    return words[0] + "".join(word.capitalize() for word in words[1:])


def write_swift() -> None:
    assets = sorted(path.stem for path in CATALOG.glob("*.imageset"))
    lines = [
        "// scripts/import-android-icons.py가 Asset Catalog에서 만든 파일입니다. 직접 고치지 않습니다.",
        "",
        "/// `Icons.xcassets`의 이미지 이름입니다. `Image(_:)`로 그립니다.",
        "public enum ManyakIcon: String, CaseIterable, Sendable {",
    ]
    lines += [f'    case {case_name(asset)} = "{asset}"' for asset in assets]
    lines += ["}", ""]
    SWIFT_OUTPUT.write_text("\n".join(lines))


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--android", required=True, type=Path, help="manyak-android 저장소 경로")
    parser.add_argument("--ref", required=True, help="리소스를 읽을 Android 커밋")
    parser.add_argument("paths", nargs="+", help="Android 저장소 기준 리소스 파일 또는 폴더")
    args = parser.parse_args()

    CATALOG.mkdir(parents=True, exist_ok=True)
    if not (CATALOG / "Contents.json").exists():
        write_json(CATALOG / "Contents.json", {"info": {"author": "xcode", "version": 1}})

    for path in args.paths:
        for source in list_sources(args.android, args.ref, path):
            name = Path(source).stem
            data = git_show(args.android, args.ref, source)
            if source.endswith(".xml"):
                write_imageset(name, f"{name}.svg", vector_to_svg(data, name), vector=True)
            else:
                write_imageset(name, Path(source).name, data, vector=False)
            print(f"{source} -> {name}.imageset")

    write_swift()
    return 0


if __name__ == "__main__":
    sys.exit(main())
