#!/usr/bin/env bash
# Darwin: nix flake update → switch → パッケージ変更差分表示 → flake.lock を差分つきで jj commit
#   既存の change は書き換えず、flake.lock の更新は常に新しい change に積む
# Linux (NixOS, Air): jj で main@origin に追従 → ビルド → パッケージ変更差分表示 → switch か boot
#   flake.lock は更新せず、jj でコミットもしない（flake.lock は Mac で更新して push する）
# Usage: ./nix-update.sh [flake-target]   (Linux のターゲットは省略するとホスト名)
# テスト用: NIX_UPDATE_OS, NIX_UPDATE_CURRENT_SYSTEM, NIX_UPDATE_DRY_RUN, NIX_UPDATE_SYNC_ONLY (Linux の処理だけに効く)
set -euo pipefail

cd "$(dirname "$0")"

# Air の clone を jj で main@origin に追従させる。ローカルの変更があるときは何も動かさずに止める
sync_with_jj() {
  if ! command -v jj >/dev/null; then
    echo "==> jj is not installed." >&2
    exit 1
  fi
  if [[ ! -d .jj ]]; then
    echo "==> This clone is not managed by jj yet. Run once:" >&2
    echo "      jj git init --colocate && jj bookmark track main@origin" >&2
    exit 1
  fi

  # @ が空で説明も無いときだけ動かす（ローカルの変更や説明を失わないため）
  if [[ "$(jj log -r @ --no-graph -T 'if(empty && description == "", "clean", "dirty")')" != "clean" ]]; then
    echo "==> The working copy has local changes or a description; not moving it. Check 'jj st'." >&2
    exit 1
  fi

  echo "==> jj git fetch"
  jj git fetch

  # main@origin にないローカルのコミット（@ の親まで）があれば動かさない
  local local_only
  local_only="$(jj log -r 'main@origin..@-' --no-graph -T 'commit_id.short() ++ " " ++ description.first_line() ++ "\n"')"
  if [[ -n "$local_only" ]]; then
    echo "==> There are local commits that are not on main@origin; not moving the working copy:" >&2
    echo "$local_only" >&2
    exit 1
  fi

  if [[ "$(jj log -r @- --no-graph -T 'commit_id')" == "$(jj log -r main@origin --no-graph -T 'commit_id')" ]]; then
    echo "==> Already on main@origin."
  else
    echo "==> jj new main@origin"
    jj new main@origin
  fi
  jj log -r @- --no-graph -T '"==> At " ++ commit_id.short() ++ " " ++ description.first_line() ++ "\n"'
}

# NixOS: flake.lock は更新せず、jj で追従 → build → 差分表示 → switch / boot を行う
update_linux() {
  local target="${1:-$(uname -n)}"
  local current="${NIX_UPDATE_CURRENT_SYSTEM:-/run/current-system}"
  local dry="${NIX_UPDATE_DRY_RUN:-}"
  local flake_ref="path:."
  local nix_opts=(--no-update-lock-file --max-jobs 1 --cores 4)

  if [[ -n "$dry" ]]; then
    echo "==> jj sync"
    echo "(dry-run) skipped"
  else
    sync_with_jj
  fi
  if [[ -n "${NIX_UPDATE_SYNC_ONLY:-}" ]]; then
    return 0
  fi

  local old_system old_kernel new_kernel
  old_system="$(readlink -f "$current")"
  old_kernel="$(dirname "$(readlink -f "$current/kernel")")"

  echo "==> Evaluating the kernel of .#nixosConfigurations.$target..."
  new_kernel="$(nix eval --raw "$flake_ref#nixosConfigurations.$target.config.boot.kernelPackages.kernel.outPath")"

  local kernel_changed=false
  if [[ "$old_kernel" != "$new_kernel" ]]; then
    kernel_changed=true
    cat <<MSG

==> The kernel changes:
      now: $old_kernel
      new: $new_kernel
    Building a kernel takes several hours on this machine (about 1 hour on a 12-core Mac).
    - Connect the power adapter and do not close the lid (sleep stops the build).
    - Memory is limited (8 GB on the Air). Add swap first if there is none (see docs/migrate-existing-nixos.md, 6.4).
    - Run this in tmux or on a console so that closing a terminal does not stop it.
    - If you stop it, running this script again resumes from the finished derivations.

MSG
    if [[ -n "$dry" ]]; then
      echo "(dry-run) assuming yes"
    else
      local answer
      read -r -p "Continue? [y/N] " answer
      if [[ "$answer" != [yY]* ]]; then
        echo "Aborted."
        exit 1
      fi
    fi
  fi

  local tmp
  tmp="$(mktemp -d)"
  # tmp is local to this function, so expand it now instead of when the trap runs
  # shellcheck disable=SC2064
  trap "rm -rf '$tmp'" EXIT

  echo "==> Building .#nixosConfigurations.$target..."
  local build_cmd=(nix build "$flake_ref#nixosConfigurations.$target.config.system.build.toplevel" "${nix_opts[@]}" --out-link "$tmp/result")
  if [[ "$kernel_changed" == true ]] && command -v systemd-inhibit >/dev/null; then
    build_cmd=(systemd-inhibit --what=sleep:idle --who=nix-update --why="kernel build" "${build_cmd[@]}")
  fi
  if command -v nom >/dev/null; then
    "${build_cmd[@]}" --log-format internal-json -v 2>&1 | nom --json
  else
    "${build_cmd[@]}" --print-build-logs
  fi

  local new_system
  new_system="$(readlink -f "$tmp/result")"
  echo ""
  if [[ "$old_system" == "$new_system" ]]; then
    echo "==> No changes."
    return 0
  fi
  echo "==> Package changes:"
  nix store diff-closures "$old_system" "$new_system"

  # initrd と kernel-params は起動時にしか効かないので、switch ではなく boot にする
  local reasons=()
  if [[ "$kernel_changed" == true ]]; then
    reasons+=("kernel")
  fi
  if [[ "$(readlink -f "$old_system/initrd")" != "$(readlink -f "$new_system/initrd")" ]]; then
    reasons+=("initrd")
  fi
  if ! cmp -s "$old_system/kernel-params" "$new_system/kernel-params"; then
    reasons+=("kernel-params")
  fi

  local action=switch
  if ((${#reasons[@]} > 0)); then
    action=boot
    echo ""
    echo "==> ${reasons[*]} changed: using 'nixos-rebuild boot' (takes effect after a reboot)."
  fi

  local rebuild_cmd=(sudo nixos-rebuild "$action" --flake "$flake_ref#$target" "${nix_opts[@]}")
  echo "==> ${rebuild_cmd[*]}"
  if [[ -n "$dry" ]]; then
    echo "(dry-run) not executed"
  else
    "${rebuild_cmd[@]}"
  fi

  if [[ "$action" == boot ]]; then
    echo ""
    echo "==> Reboot to use the new generation: sudo reboot"
    echo "    (if it does not boot, pick the previous generation in the systemd-boot menu)"
  fi
}

case "${NIX_UPDATE_OS:-$(uname -s)}" in
  Linux)
    update_linux "${1:-}"
    exit 0
    ;;
esac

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
