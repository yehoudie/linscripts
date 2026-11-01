#!/bin/bash

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"
sh_name=installVSCodium.sh

vs=
# dl_dir="/tmp"
dl_dir="$HOME/Downloads"
target="/opt/vscodium"

function printUsage() {
    echo "Usage: $sh_name [-t <dir>]  [-v <version>] [-f <file>] [-h]"
    return 0;
}

function printHelp() {
    printUsage
    echo ""
    echo "-f Downloaded vsCodium tar.gz file."
    echo "-t Target installation directory of VsCodium. Default: /opt/vscodium/"
    echo "-v Full version string to download a vsCodium.tar.gz file."
    echo "-h Print this."
    return 0;
}

function install() {
    local file=$1
    local target=$2
    
    sudo tar -xvzf "$file" -C "$target"
    sudo chown root "$target/chrome-sandbox"
    sudo chmod 4755 "$target/chrome-sandbox"
}

while (("$#")); do
    case "$1" in
        -f| --file)
            file=$2
            shift 2
            ;;
        -t| --target-dir)
            target=$2
            shift 2
            ;;
        -v| --version)
            vs=$2
            shift 2
            ;;
        -h | --help)
            help=1
            break
            ;;
        -* | --usage)
            usage=1
            break
            ;;
        *) # No more options
            break
            ;;
    esac
done

if [[ ${usage} == 1 ]]; then
    printUsage
    exit $?
fi

if [[ ${help} == 1 ]]; then
    printHelp
    exit $?
fi

if [[ ${file} == "" && ${vs} == "" ]]; then
    echo [e] No file or version info given!
    echo 
    printHelp
    exit $?
fi

if [[ ${vs} != "" ]]; then
    file="$dl_dir/VSCodium.tar.gz"
    url="https://github.com/VSCodium/vscodium/releases/download/$vs/VSCodium-linux-x64-$vs.tar.gz"
    
    echo "url: "$url
    echo "version: "$vs
    echo "download dir: "$dl_dir
    echo "downloading vs $vs to $file"   
    
    wget "$url" -O "$file"

    if [[ $? != 0 ]]; then
        echo [e] download failed!
        exit $?
    fi
    
fi

echo "file: "$file
echo "target dir: "$target

install "$file" "$target"

exit $?
