#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PACKAGE_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
PKGBUILD_PATH="$PACKAGE_DIR/PKGBUILD"

fail() { printf 'FAIL: %s\n' "$1" >&2; exit 1; }
pass() { printf 'PASS: %s\n' "$1"; }

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

[[ -f "$PKGBUILD_PATH" ]] || fail "falta PKGBUILD"

for dep in bash age tar gzip python; do
  grep -Eq "depends=.*['\"]${dep}['\"]|['\"]${dep}['\"]" "$PKGBUILD_PATH" \
    || fail "PKGBUILD no declara dependencia $dep"
done
grep -Eq "python3|'python'" "$PKGBUILD_PATH" || fail "PKGBUILD no cubre python3"
pass "dependencias bash, age, tar, gzip y python (python3)"

if grep -R -E 'secrets\.tar\.gz\.age' "$PACKAGE_DIR" --exclude-dir=.git | grep -v tests; then
  fail "el repo -arch no debe contener ni nombrar el bundle cifrado"
fi
if [[ -f "$PACKAGE_DIR/secrets.tar.gz.age" ]]; then
  fail "el paquete no debe incluir secrets.tar.gz.age"
fi
pass "sin bundle cifrado ni frases en el repo"

grep -q 'usr/bin/aur-secrets' "$PKGBUILD_PATH" || fail "package() no instala /usr/bin/aur-secrets"
pass "instala el CLI en /usr/bin/"

[[ -f "$PACKAGE_DIR/.SRCINFO" ]] || fail "falta .SRCINFO"
pass ".SRCINFO presente"

if command -v makepkg >/dev/null 2>&1; then
  cp -a "$PACKAGE_DIR/." "$tmp_dir/build"
  (
    cd "$tmp_dir/build"
    rm -rf src pkg ./*.pkg.tar.*
    makepkg --nodeps --noconfirm >/dev/null
  )
  shopt -s nullglob
  pkgs=("$tmp_dir/build"/aur-secrets-*.pkg.tar.*)
  shopt -u nullglob
  [[ ${#pkgs[@]} -ge 1 ]] || fail "makepkg no produjo aur-secrets-*.pkg.tar.*"
  tar_listing="$tmp_dir/tar.list"
  pkg_root="$tmp_dir/root"
  mkdir -p "$pkg_root"
  bsdtar -tvf "${pkgs[0]}" >"$tar_listing"
  bsdtar -xf "${pkgs[0]}" -C "$pkg_root"
  grep -q 'usr/bin/aur-secrets' "$tar_listing" || fail "el paquete no contiene usr/bin/aur-secrets"
  grep -q 'secrets.tar.gz.age' "$tar_listing" && fail "el paquete contiene el bundle"
  pass "paquete instala /usr/bin/aur-secrets y no incluye el bundle"
  diff -u "$PACKAGE_DIR/.SRCINFO" <(cd "$PACKAGE_DIR" && makepkg --printsrcinfo) ||
    fail ".SRCINFO está desincronizado respecto a PKGBUILD"
  pass ".SRCINFO sincronizado con PKGBUILD"
else
  echo "SKIP: makepkg no está en este host; CI archlinux:latest cubre el empaquetado"
fi
