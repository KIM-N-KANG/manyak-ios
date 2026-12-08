#!/bin/sh
# swift-format으로 포맷을 자동 수정합니다.
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

xcrun swift-format format --in-place --recursive --parallel App/Manyak Core Feature Tests Package.swift
