#!/usr/bin/env bash

die() {
    printf '%s\n' "$*" >&2
    exit 1
}

normalize_digits() {
    local value=$1
    value=${value//۰/0}; value=${value//۱/1}; value=${value//۲/2}
    value=${value//۳/3}; value=${value//۴/4}; value=${value//۵/5}
    value=${value//۶/6}; value=${value//۷/7}; value=${value//۸/8}
    printf '%s' "${value//۹/9}"
}

usage() {
    cat <<'EOF'
Usage:
