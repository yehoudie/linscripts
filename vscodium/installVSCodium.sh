#!/bin/bash
set -euo pipefail

sh_name="$(basename "$0")"

usage=0
help=0
FLAG_INSTALL=1
FLAG_ADD_DESKTOP=2
flags=$FLAG_INSTALL
vs=
file=
dl_dir="$HOME/Downloads"
target="/opt/vscodium"
staging_dir=""
backup_dir=""
repo="VSCodium/vscodium"
app_dir="$HOME/.local/share/applications"
desktop_file="$app_dir/vscodium.desktop"

function printUsage() {
    echo "Usage: $sh_name [-t <dir>]  [-v <version>] [-f <file>] [-d] [-h]"
    return 0;
}

function printHelp() {
    printUsage
    echo ""
    echo "-d Add .desktop file."
    echo "-f Downloaded vsCodium tar.gz file."
    echo "-t Target installation directory of VsCodium. Default: /opt/vscodium"
    echo "-v Full version string to download a vsCodium.tar.gz file."
    echo "-h Print this."
    echo ""
    echo "Defaults to download most recent version and install it to /opt/vscodium"
    return 0;
}

function installVSCodium() {
    local file=$1
    local target=$2
    case "$target" in
        ""|/|/usr|/opt|/home|/etc|/var|/bin|/sbin|/lib|/lib64|/boot)
            echo "[e] refusing to install into '$target'!" >&2
            return 1
            ;;
        /*) 
            : 
            ;;
        *)
            echo "[e] target must be an absolute path, got '$target'!" >&2
            return 1
            ;;
    esac
    staging_dir="${target}.staging.$$"
    
    # extract to staging first: a failed/partial unpack never becomes live
    echo "extracting"
    sudo rm -rf "$staging_dir"
    sudo mkdir -p "$staging_dir"
    sudo tar -xzf "$file" -C "$staging_dir"

    echo "changing owner and permissions of chrome-sandbox"
    sudo chown root "$staging_dir/chrome-sandbox"
    sudo chmod 4755 "$staging_dir/chrome-sandbox"
    
    # now replace the target dir
    backup_dir="${target}.old.$$"

    if [[ -e "$target" ]];
    then
        sudo mv -T "$target" "$backup_dir"
    fi

    if ! sudo mv -T "$staging_dir" "$target";
    then
        echo "[e] swap failed, restoring previous install" >&2
        [[ -d "$backup_dir" ]] && sudo mv -T "$backup_dir" "$target"
        return 1
    fi

    sudo rm -rf "$backup_dir"
}

function addDesktopEntry()
{
    local target=$1
    local dir=$2
    local file=$3

    mkdir -p $dir

    echo "[Desktop Entry]
Name=VSCodium
Comment=Coding IDE for different languages
Exec=$target/codium
Terminal=false
Icon=$target/resources/app/resources/linux/code.png
Type=Application
Categories=Development;IDE;TextEditor;
Keywords=Text;Editor;Ide;
Version=1.0" >> "$file"
}

function cleanupStaging() {
    if [[ -n "$staging_dir" && -d "$staging_dir" ]];
    then
        echo "[i] cleaning up $staging_dir" >&2
        sudo rm -rf "$staging_dir"
    fi
    if [[ -n "$backup_dir" && -d "$backup_dir" && ! -e "$target" ]];
    then
        sudo mv -T "$backup_dir" "$target"
    fi
}
trap cleanupStaging EXIT

function fetchRelease() {
    local version=$1
    local release_url

    if [[ -z "$version" ]]; then
        release_url="https://api.github.com/repos/${repo}/releases/latest"
    else
        release_url="https://api.github.com/repos/${repo}/releases/tags/${version}"
    fi

    curl -fsSL -H 'Accept: application/vnd.github+json' "$release_url"
}

function checkCurrentVersion() {
    local vs=$1
    local package_json="$target/resources/app/package.json"
    if [[ ! -r $package_json ]]
    then
        return 0
    fi
    local installed_vs="$(grep -m1 -oP '"version":\s*"\K[^"]+' "$package_json")"
    echo "installed version: $installed_vs"

    if [[ $installed_vs < $vs ]];
    then
        return 0
    fi

    echo "installed version $installed_vs is greater or equal to downloaded version $vs."
    read -p "continue installing? yN: " choice
    case $choice in
        [yY]* )
            return 0
            ;;
        *)
            return 1
            ;;
    esac
    return 1
}

while (("$#")); do
    case "$1" in
        -d | --desktop)
            flags=$((flags | FLAG_ADD_DESKTOP))
            shift 1
            ;;
        -f| --file) [[ $# -ge 2 ]] || { echo "[e] -f needs a value" >&2; exit 2; }
            file=$2
            shift 2
            ;;
        -t| --target-dir) [[ $# -ge 2 ]] || { echo "[e] -t needs a value" >&2; exit 2; }
            target=$2
            while [[ "$target" == */ ]]; do target="${target%/}"; done
            shift 2
            ;;
        -v| --version) [[ $# -ge 2 ]] || { echo "[e] -v needs a value" >&2; exit 2; }
            vs=$2
            shift 2
            ;;
        -h | --help)
            help=1
            break
            ;;
        -*)
            usage=1
            break
            ;;
        *) # No more options
            break
            ;;
    esac
done

if [[ ${usage} == 1 ]];
then
    printUsage
    exit 2
fi

if [[ ${help} == 1 ]];
then
    printHelp
    exit 0
fi

if [[ -n "$file" && -n "$vs" ]];
then
    echo "[e] Both file and version given. Choose one!" >&2
    exit 1
fi

if [[ -n "$file" ]]; 
then
    [[ -r "$file" ]] || { 
        echo "[e] Cannot read file: $file" >&2; exit 1; 
    }
fi

if [[ -z "$file" ]]; 
then
    echo "fetching release json of version $vs"
    if ! release_json="$(fetchRelease "$vs")"; 
    then
        echo "[e] No release found for version '${vs:-latest}'!" >&2
        echo
        printHelp
        exit 1
    fi

    vs="$(grep -m1 -oP '"tag_name":\s*"\K[^"]+' <<<"$release_json")"

    asset_url="$(grep -oP '"browser_download_url":\s*"\K[^"]+' <<<"$release_json" \
                 | grep -P '/VSCodium-linux-x64-[^/]*\.tar\.gz$')"

    if [[ -z "$asset_url" || "$asset_url" == *$'\n'* ]];
    then
        echo "[e] expected exactly one linux x64 tarball in release ${vs:-?}!" >&2
        exit 1
    fi

    asset_name="${asset_url##*/}"
    file="$dl_dir/$asset_name"

    echo "url: $asset_url"
    echo "version: $vs"

    echo "checking current installed version at target"
    if checkCurrentVersion $vs; then
        flags=$((flags | FLAG_INSTALL))
    else
        flags=$((flags & ~FLAG_INSTALL))
    fi

    if [[ $(( flags & FLAG_INSTALL )) -eq $(( FLAG_INSTALL )) ]];
    then
        echo "download dir: $dl_dir"
        echo "downloading $asset_name to $file"

        if [[ -r "$file" && -r "$file.sha256" ]] && (cd "$dl_dir" && sha256sum --status -c "$asset_name.sha256");
        then
            echo "Already downloaded and verified: $file"
        else
            mkdir -p "$dl_dir"
            curl -fL --progress-bar --remove-on-error -o "$file" "$asset_url"
            curl -fsSL --remove-on-error -o "$file.sha256" "$asset_url.sha256"
            echo "checking hash"
            (cd "$dl_dir" && sha256sum -c "$asset_name.sha256")
        fi

        echo "checking hash"
        (cd "$dl_dir" && sha256sum -c "$asset_name.sha256")
    fi
fi

echo "target dir: $target"

if [[ $(( flags & FLAG_INSTALL )) -eq $(( FLAG_INSTALL )) ]];
then
    echo "installing $file"
    installVSCodium "$file" "$target"
fi

if [[ $(( flags & FLAG_ADD_DESKTOP )) -eq $(( FLAG_ADD_DESKTOP )) ]];
then
    echo "adding desktop entry"
    addDesktopEntry $target $app_dir $desktop_file
fi

exit $?
