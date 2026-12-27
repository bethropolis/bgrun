#!/usr/bin/env bash
set -euo pipefail

if [[ "$(uname -s)" != "Linux" ]]; then
  echo "This install script is intended for Linux."
  exit 1
fi

find_blood() {
  if [[ -n "${BLOOD:-}" ]]; then
    printf '%s\n' "$BLOOD"
    return 0
  fi
  if command -v blood >/dev/null 2>&1; then
    command -v blood
    return 0
  fi
  if [[ -x "${HOME}/.blood/bin/blood" ]]; then
    printf '%s\n' "${HOME}/.blood/bin/blood"
    return 0
  fi
  return 1
}

install_skill=false
print_skill=false

usage() {
  cat <<'USAGE'
Usage: ./install.sh [--install-skill] [--print-skill]

Builds and installs the Blood implementation of bgrun. Requires the Blood
compiler (0.0.19+), found via $BLOOD, PATH, or ~/.blood/bin/blood.

  --install-skill  Copy docs/bgrun skill to ~/.config/opencode/skills/<skill name>/
  --print-skill    Print docs/bgrun/SKILL.md to stdout and exit unless combined
USAGE
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --install-skill)
      install_skill=true
      shift
      ;;
    --print-skill)
      print_skill=true
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1"
      usage
      exit 1
      ;;
  esac
done

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$repo_root"

skill_src_dir="${repo_root}/docs/bgrun"
skill_file="${skill_src_dir}/SKILL.md"

if [[ ! -f "$skill_file" ]]; then
  echo "Skill file not found at ${skill_file}"
  exit 1
fi

if $print_skill && ! $install_skill; then
  cat "$skill_file"
  exit 0
fi

skill_name="$(awk -F': ' '/^name: /{print $2; exit}' "$skill_file")"
if [[ -z "$skill_name" ]]; then
  skill_name="bgrun"
fi

color_primary=$'\033[38;2;0;214;255m'
color_secondary=$'\033[38;2;160;100;255m'
color_reset=$'\033[0m'

banner=$(cat <<'BANNER'
 ███████████    █████████  ███████████   █████  █████ ██████   █████
▒▒███▒▒▒▒▒███  ███▒▒▒▒▒███▒▒███▒▒▒▒▒███ ▒▒███  ▒▒███ ▒▒██████ ▒▒███ 
 ▒███    ▒███ ███     ▒▒▒  ▒███    ▒███  ▒███   ▒███  ▒███▒███ ▒███ 
 ▒██████████ ▒███          ▒██████████   ▒███   ▒███  ▒███▒▒███▒███ 
 ▒███▒▒▒▒▒███▒███    █████ ▒███▒▒▒▒▒███  ▒███   ▒███  ▒███ ▒▒██████ 
 ▒███    ▒███▒▒███  ▒▒███  ▒███    ▒███  ▒███   ▒███  ▒███  ▒▒█████ 
 ███████████  ▒▒█████████  █████   █████ ▒▒████████   █████  ▒▒█████
▒▒▒▒▒▒▒▒▒▒▒    ▒▒▒▒▒▒▒▒▒  ▒▒▒▒▒   ▒▒▒▒▒   ▒▒▒▒▒▒▒▒   ▒▒▒▒▒    ▒▒▒▒▒ 
BANNER
)

echo
while IFS= read -r line; do
  line=${line//█/${color_primary}█${color_reset}}
  line=${line//▒/${color_secondary}▒${color_reset}}
  printf '%b\n' "$line"
done <<< "$banner"
echo
echo

blood_bin="$(find_blood || true)"
if [[ -z "$blood_bin" || ! -x "$blood_bin" ]]; then
  echo "Blood compiler not found (set BLOOD, or put it on PATH / at ~/.blood/bin/blood)."
  echo "Install it from https://github.com/anomalyco/blood:"
  echo "  curl -fsSL https://github.com/anomalyco/blood/raw/v0.0.19/tools/install/install.sh -o /tmp/blood-install.sh"
  echo "  sh /tmp/blood-install.sh --version 0.0.19"
  echo "  export PATH=\"\$HOME/.blood/bin:\$PATH\""
  exit 1
fi

echo "==> Building bgrun (release) with Blood..."
mkdir -p "${repo_root}/blood/target"
(
  cd "${repo_root}/blood"
  "$blood_bin" pkg fetch
  "$blood_bin" build bgrun.cli.main -o target/bgrun
  "$blood_bin" build bgrun.daemon.main -o target/bgrun-daemon
)

install_dir="${HOME}/.local/bin"
mkdir -p "$install_dir"

echo "==> Installing binaries to ${install_dir}..."
install -m 0755 "${repo_root}/blood/target/bgrun" "$install_dir/bgrun"
install -m 0755 "${repo_root}/blood/target/bgrun-daemon" "$install_dir/bgrun-daemon"

if $install_skill; then
  if command -v opencode >/dev/null 2>&1 || [[ -d "${HOME}/.config/opencode" ]]; then
    skills_dir="${HOME}/.config/opencode/skills"
    skill_target="${skills_dir}/${skill_name}"
    echo "==> Installing skill to ${skill_target}..."
    mkdir -p "$skill_target"
    cp -a "${skill_src_dir}/." "$skill_target/"
  else
    echo "==> OpenCode not detected; skipping skill install."
  fi
fi

echo "==> Installing shell completions..."
completions_src="${repo_root}/packaging/completions"

# Fish
if command -v fish >/dev/null 2>&1; then
  fish_completions_dir="${HOME}/.config/fish/completions"
  mkdir -p "$fish_completions_dir"
  install -m 0644 "${completions_src}/bgrun.fish" "${fish_completions_dir}/bgrun.fish"
  echo "  fish:   ${fish_completions_dir}/bgrun.fish"
fi

# Bash (user-local, compatible with bash-completion@2)
if command -v bash >/dev/null 2>&1; then
  bash_completions_dir="${HOME}/.local/share/bash-completion/completions"
  mkdir -p "$bash_completions_dir"
  install -m 0644 "${completions_src}/bgrun.bash" "${bash_completions_dir}/bgrun"
  echo "  bash:   ${bash_completions_dir}/bgrun"
fi

# Zsh
if command -v zsh >/dev/null 2>&1; then
  zsh_completions_dir="${HOME}/.zsh/completions"
  mkdir -p "$zsh_completions_dir"
  install -m 0644 "${completions_src}/bgrun.zsh" "${zsh_completions_dir}/_bgrun"
  echo "  zsh:    ${zsh_completions_dir}/_bgrun"
  # Ensure ~/.zsh/completions is in fpath
  if ! grep -qF "${zsh_completions_dir}" "${HOME}/.zshrc" 2>/dev/null; then
    echo "  zsh:    Add 'fpath+=(\"${zsh_completions_dir}\")' to ~/.zshrc and run 'compinit'"
  fi
fi

if [[ ":$PATH:" != *":${install_dir}:"* ]]; then
  echo
  echo "==> PATH update needed"
  echo "${install_dir} is not in your PATH."
  echo "Add this to your shell profile:"
  echo "  export PATH=\"${install_dir}:\$PATH\""
fi

echo
echo "==> Done! Installed bgrun to ${install_dir}"
