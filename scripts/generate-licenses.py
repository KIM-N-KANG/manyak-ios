#!/usr/bin/env python3
"""앱 빌드 단계에서 오픈소스 고지 목록을 만듭니다.

앱의 Package.resolved에 있는 Swift Package Manager 의존성마다 받은 소스의 라이선스 파일을 읽고,
저장소에 둔 번들 글꼴의 OFL 원문을 더해 JSON 하나로 씁니다. 마이의 오픈소스 라이선스 화면이 이 파일을 읽습니다.

    scripts/generate-licenses.py <Package.resolved> <글꼴 라이선스 폴더> <출력 JSON> <받은 소스 폴더 후보>...

받은 소스 폴더 후보는 앞에서부터 찾고, 의존성의 라이선스 파일을 찾지 못하면 Release는 실패하고
그 밖의 구성은 경고만 남깁니다. 의존성이 바뀌어도 목록이 저절로 따라가므로 손으로 고치지 않습니다.
Python 3.9 표준 라이브러리만 씁니다.
"""

import json
import os
import re
import sys

LICENSE_FILE = re.compile(r"^(licen[cs]e|copying)(\.(txt|md))?$", re.IGNORECASE)

# 본문에서 라이선스 종류를 가립니다. 앞의 것부터 봅니다.
KINDS = [
    ("Apache License 2.0", re.compile(r"Apache License,?\s+Version 2\.0", re.IGNORECASE)),
    ("SIL Open Font License 1.1", re.compile(r"SIL OPEN FONT LICENSE", re.IGNORECASE)),
    ("MIT License", re.compile(r"Permission is hereby granted, free of charge", re.IGNORECASE)),
    (
        "BSD 3-Clause License",
        re.compile(r"may be used to endorse or promote products", re.IGNORECASE),
    ),
    ("BSD 2-Clause License", re.compile(r"Redistribution and use in source and binary forms", re.IGNORECASE)),
    ("zlib License", re.compile(r"This software is provided 'as-is'", re.IGNORECASE)),
]

# 저장소에 둔 글꼴 OFL 원문입니다. 파일 이름, 표시 이름, 주소 순서입니다.
FONTS = [
    ("maru-buri-OFL.txt", "MaruBuri", "https://hangeul.naver.com/font"),
    ("pretendard-OFL.txt", "Pretendard", "https://github.com/orioncactus/pretendard"),
]


def kind_of(text):
    """가리지 못하면 빈 문자열입니다. 화면이 그 묶음 제목을 자기 문구로 붙입니다."""
    for name, pattern in KINDS:
        if pattern.search(text):
            return name
    return ""


def checkout_name(location):
    name = location.rstrip("/").rsplit("/", 1)[-1]
    return name[:-4] if name.endswith(".git") else name


def find_license(candidates, name):
    for root in candidates:
        folder = os.path.join(root, name)
        if not os.path.isdir(folder):
            continue
        for entry in sorted(os.listdir(folder)):
            if LICENSE_FILE.match(entry):
                with open(os.path.join(folder, entry), encoding="utf-8", errors="replace") as handle:
                    return handle.read().strip()
    return None


def main(argv):
    if len(argv) < 5:
        print(__doc__, file=sys.stderr)
        return 2
    resolved_path, fonts_dir, output_path = argv[1], argv[2], argv[3]
    candidates = [path for path in argv[4:] if path]
    is_release = os.environ.get("CONFIGURATION") == "Release"

    with open(resolved_path, encoding="utf-8") as handle:
        pins = json.load(handle).get("pins", [])

    entries = []
    missing = []
    for pin in pins:
        location = pin.get("location", "")
        name = checkout_name(location)
        text = find_license(candidates, name)
        if text is None:
            missing.append(name)
        url = location[:-4] if location.endswith(".git") else location
        entries.append({"name": name, "license": kind_of(text or ""), "text": text, "url": url})

    for file_name, name, url in FONTS:
        with open(os.path.join(fonts_dir, file_name), encoding="utf-8") as handle:
            text = handle.read().strip()
        entries.append({"name": name, "license": kind_of(text), "text": text, "url": url})

    if missing:
        level = "error" if is_release else "warning"
        print(f"{level}: 라이선스 파일을 찾지 못한 의존성: {', '.join(missing)}", file=sys.stderr)
        if is_release:
            return 1

    os.makedirs(os.path.dirname(output_path), exist_ok=True)
    with open(output_path, "w", encoding="utf-8") as handle:
        json.dump(entries, handle, ensure_ascii=False, indent=1, sort_keys=True)
        handle.write("\n")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
