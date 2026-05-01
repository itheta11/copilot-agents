#!/usr/bin/env bash

set -euo pipefail

OUTPUT_FILE="${1:-output/review.txt}"

on_error() {
    local exit_code=$?
    echo "Error preparing local review: ${BASH_COMMAND} exited with code ${exit_code}" >&2
    exit "${exit_code}"
}
trap on_error ERR

echo "[1/5] Validating solution build..."
dotnet build --configuration Release

echo "[2/5] Preparing output file..."
output_dir=$(dirname "${OUTPUT_FILE}")
if [[ -n "${output_dir}" && "$output_dir" != "." && ! -d "$output_dir" ]]; then
    mkdir -p "${output_dir}"
fi

# If file exists, clear old content
if [[ -f "${OUTPUT_FILE}" ]]; then
    > "${OUTPUT_FILE}"
fi

echo "[3/5] Generating local git diff..."
mapfile -t unstaged_files < <(git diff --name-only)
mapfile -t staged_files < <(git diff --cached --name-only)
mapfile -t untracked_files < <(git ls-files --others --exclude-standard)

mapfile -t all_changed_files < <(printf "%s\n" "${unstaged_files[@]}" "${staged_files[@]}" "${untracked_files[@]}" | awk 'NF' | sort -u)

echo "[4/5] Applying code-impact gate and preparing review content..."

code_pattern='\.(cs$|csproj$|sln|props|targets|cshtml|razor|js|jsx|ts|tsx|xml)$'
mapfile -t code_changed_files < <(printf "%s\n" "${all_changed_files[@]}" | grep -E "${code_pattern}" || true)
echo "Total changed files: ${#all_changed_files[@]}, code-impacting files: ${#code_changed_files[@]}"

{
    echo "# Local Review"
    echo
} > "${OUTPUT_FILE}"

if [[ ${#code_changed_files[@]} -gt 0 ]]; then
    {
        echo "## Code-Impacting Changes"
        echo
        for file in "${code_changed_files[@]}"; do
            echo "- ${file}"
        done
        echo
    } >> "${OUTPUT_FILE}"
else
    {
        echo "## No Code-Impacting Changes Detected"
        echo
    } >> "${OUTPUT_FILE}"
fi

# Keep review scope limited to code-impact files only
unstaged_diff="$(git diff --no-color -- "${code_changed_files[@]}")"
staged_diff="$(git diff --cached --no-color -- "${code_changed_files[@]}")"

{
    echo "## Unstaged Changes"
    echo
    if [[ -n "${unstaged_diff}" ]]; then
        echo '```diff'
        echo "${unstaged_diff}"
        echo '```'
    else
        echo "_No unstaged changes._"
    fi
    echo
} >> "${OUTPUT_FILE}"

{
    echo "## Staged Changes"
    echo
    if [[ -n "${staged_diff}" ]]; then
        echo '```diff'
        echo "${staged_diff}"
        echo '```'
    else
        echo "_No staged changes._"
    fi
    echo
} >> "${OUTPUT_FILE}"

echo "[5/5] Local review prepared at ${OUTPUT_FILE}"
exit 0