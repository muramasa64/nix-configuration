#!/usr/bin/env bash
# nix flake update → switch → パッケージ変更差分表示 → flake.lock を差分つきで jj commit
# 既存の change は書き換えず、flake.lock の更新は常に新しい change に積む
# Usage: ./nix-update.sh [flake-target]
set -euo pipefail

cd "$(dirname "$0")"

# フレークのターゲットを決定（引数 > ユーザー名で自動検出）
if [[ -n "${1:-}" ]]; then
  flake_target="$1"
elif [[ "$USER" == "isobe" ]]; then
  flake_target="work"
else
  flake_target="home"
fi

# @ が空で説明も無いときだけそのまま使い、それ以外は jj new で上に積む（既存の change を書き換えない）
# BEGIN jj-helpers
orig_change=""
created_change=false

prepare_change() {
  orig_change="$(jj log -r @ --no-graph -T 'change_id')"
  if [[ "$(jj log -r @ --no-graph -T 'if(empty && description == "", "clean", "dirty")')" == "clean" ]]; then
    return
  fi
  echo "==> @ is not an empty undescribed change; creating a new change on top."
  jj new
  created_change=true
}

restore_change() {
  if [[ "$created_change" == true ]]; then
    jj edit "$orig_change"
  fi
}
# END jj-helpers

prepare_change

# 現在のシステムクロージャと flake.lock を保存
old_system="$(readlink /run/current-system)"
old_lock="$(mktemp)"
trap 'rm -f "$old_lock"' EXIT
cp flake.lock "$old_lock"

# flake.lock を更新
echo "==> Updating flake inputs..."
nix flake update

# 新しい設定に切り替え（nix-output-monitor で進捗表示）
echo "==> Switching to .#$flake_target..."
sudo nix run nix-darwin --extra-experimental-features 'flakes nix-command' -- switch --flake ".#$flake_target" --log-format internal-json -v 2>&1 | nom --json

# バージョン変更を表示
new_system="$(readlink /run/current-system)"
echo ""
if [[ "$old_system" != "$new_system" ]]; then
  echo "==> Package changes:"
  nix store diff-closures "$old_system" "$new_system"
else
  echo "==> No package changes."
fi

if cmp -s "$old_lock" flake.lock; then
  echo "==> flake.lock unchanged; skipping jj commit."
  restore_change
  exit 0
fi

# input ごとの rev・日付の変化（GitHub なら compare URL も）
inputs="$(jq -rn --slurpfile o "$old_lock" --slurpfile n flake.lock '
  def rev: (.rev // "?")[0:7];
  def date: if .lastModified then (.lastModified | strftime("%Y-%m-%d")) else "?" end;
  def id: .rev // .narHash;
  $o[0].nodes as $O | $n[0].nodes as $N
  | ([$O, $N | keys[]] | unique - ["root"])[] as $k
  | $O[$k].locked as $a | $N[$k].locked as $b
  | if $a == null and $b == null then empty
    elif $a == null then "- \($k): (new) \($b | rev) (\($b | date))"
    elif $b == null then "- \($k): \($a | rev) (\($a | date)) (removed)"
    elif ($a | id) == ($b | id) then empty
    else "- \($k): \($a | rev) (\($a | date)) -> \($b | rev) (\($b | date))"
      + (if $b.type == "github" and $a.rev and $b.rev
         then "\n  https://github.com/\($b.owner)/\($b.repo)/compare/\($a.rev[0:12])...\($b.rev[0:12])"
         else "" end)
    end
')"

# パッケージの版の変化（出力名を落とし、追加は +・削除は - を付ける）
packages=""
if [[ "$old_system" != "$new_system" ]] && command -v nvd >/dev/null; then
  packages="$(nvd --color never diff "$old_system" "$new_system" 2>/dev/null | awk '
    function strip(s,   n, i, parts, seen, out, v) {
      n = split(s, parts, /, /)
      out = ""
      for (i = 1; i <= n; i++) {
        v = parts[i]
        sub(/-(([a-z]+-)?completions|man|dev|doc|devdoc|info|bin|lib|debug)$/, "", v)
        if (!(v in seen)) { seen[v] = 1; out = out (out == "" ? "" : ", ") v }
      }
      return out
    }
    /^\[[UDCAR]/ {
      kind = substr($1, 2, 1)
      name = $3
      rest = $0
      sub(/^\[[^]]*\] +#[0-9]+ +[^ ]+ +/, "", rest)
      if (kind == "A") { print "- +" name " " strip(rest) }
      else if (kind == "R") { print "- -" name " " strip(rest) }
      else {
        split(rest, vs, / -> /)
        print "- " name " " strip(vs[1]) " -> " strip(vs[2])
      }
    }
    /^Closure size:/ { print "- " $0 }
  ')" || packages=""
fi

msg="chore: flake update"
if [[ -n "$inputs" ]]; then
  msg+=$'\n\nInputs:\n'"$inputs"
fi
if [[ -n "$packages" ]]; then
  msg+=$'\n\nPackages:\n'"$packages"
fi

echo "==> Committing flake.lock..."
jj commit flake.lock -m "$msg"
