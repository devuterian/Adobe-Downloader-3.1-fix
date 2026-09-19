#!/bin/zsh

set -euo pipefail

target_dir="${1:-}"

if [[ -z "$target_dir" ]]; then
    target_dir="$(osascript -e 'POSIX path of (choose folder with prompt "Adobe Downloader로 받은 제품 폴더를 선택하세요")')"
fi

if [[ ! -d "$target_dir" ]]; then
    echo "폴더를 찾을 수 없습니다: $target_dir"
    exit 1
fi

fixed_count=0

while IFS= read -r -d '' json_path; do
    backup_path="${json_path}.before-full-package-fix"
    created_backup=0
    if [[ ! -e "$backup_path" ]]; then
        cp -p "$json_path" "$backup_path"
        created_backup=1
    fi

    removed_count="$(osascript -l JavaScript - "$json_path" <<'JXA'
function run(argv) {
    const path = argv[0];
    const data = $.NSData.dataWithContentsOfFile(path);
    if (!data) throw new Error(`파일을 읽을 수 없습니다: ${path}`);

    const source = $.NSString.alloc.initWithDataEncoding(data, $.NSUTF8StringEncoding).js;
    const root = JSON.parse(source);
    let removed = 0;

    function removeDeltaMetadata(value) {
        if (Array.isArray(value)) {
            value.forEach(removeDeltaMetadata);
            return;
        }
        if (!value || typeof value !== "object") return;

        if (Object.prototype.hasOwnProperty.call(value, "DeltaPackages")) {
            delete value.DeltaPackages;
            removed += 1;
        }
        Object.keys(value).forEach(key => removeDeltaMetadata(value[key]));
    }

    removeDeltaMetadata(root);
    if (removed === 0) return "0";

    const output = JSON.stringify(root, null, 2) + "\n";
    const ok = $(output).writeToFileAtomicallyEncodingError(
        $(path),
        true,
        $.NSUTF8StringEncoding,
        null
    );
    if (!ok) throw new Error(`파일을 저장할 수 없습니다: ${path}`);
    return String(removed);
}
JXA
)"

    if [[ "$removed_count" != "0" ]]; then
        fixed_count=$((fixed_count + 1))
        echo "보정 완료: $json_path"
    elif (( created_backup == 1 )); then
        rm "$backup_path"
    fi
done < <(find "$target_dir" -type f -name application.json -print0)

if (( fixed_count == 0 )); then
    echo "바꿀 application.json이 없습니다. Adobe Downloader에서 일반 다운로드를 먼저 완료해 주세요."
else
    echo "완료: ${fixed_count}개 제품을 full package 설치로 고정했습니다."
    echo "이제 Adobe Downloader에서 Install을 누르면 됩니다."
fi

echo
read -r "?Enter를 누르면 닫힙니다."
