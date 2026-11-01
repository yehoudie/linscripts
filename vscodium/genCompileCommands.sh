#!/bin/bash

# [
#     {
#         "directory": "/home/yeazi/src/network/filesharer",
#         "command": "gcc -o build/FShare -Wl,-z,relro,-z,now -D_FILE_OFFSET_BITS=64 -L/usr/lib -lcrypto src/fshare.c -Ishared",
#         "file": "src/fshare.c"
#     },
#     {
#     },
# ]

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"

FLAG_RECURSIVE=1

directory=
command=
src_dir=
of=compile_commands.json.test

function printUsage() {
    printf "Usage: %s -d <dir> -c <cmd> -s <src> [-o <outfile>]] [-r] [-v] [-h]\n" $0
    return 0;
}

function printHelp() {
    printUsage
    printf "\n"
    printf "%s gcc command\n" "-c"
    printf "%s absolute project root dir\n" "-d"
    printf "%s absolute or relative to -d src file dir\n" "-s"
    printf "%s recursive dir iteration\n" "-r"
    printf "%s output file\n" "-o"
    printf "\n"
    printf "%s show help\n" "-h"

    return 0;
}



while (("$#")); do
    case "$1" in
        -c | --command)
            command=$2
            shift 2
            ;;
        -d | --directory)
            directory=$2
            shift 2
            ;;
        -s | --source)
            src_dir=$2
            shift 2
            ;;
        -o | --out-file)
            of=$2
            shift 2
            ;;
        -r | --recursive)
            flags=$((flags | $FLAG_RECURSIVE))
            shift 1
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

if [[ ${help} == 1 ]]; then
    printHelp
    exit $?
fi

if [[ -z ${command} ]]; then
    echo "[e] no command set!"
    usage=1
fi
if [[ -z ${directory} ]]; then
    echo "[e] no directory set!"
    usage=1
fi
if [[ -z ${src_dir} ]]; then
    echo "[e] no source dir set!"
    usage=1
fi

if [[ ${usage} == 1 ]]; then
    printUsage
    exit $?
fi

echo "command: "${command}
echo "directory: "${directory}
echo "src_dir: "${src_dir}
echo "of: "${of}
echo "flags: "${flags}
echo "  recursive: "$((flags & $FLAG_RECURSIVE))
echo -e

#     {
#         "directory": "/home/yeazi/src/network/filesharer",
#         "command": "gcc -o build/FShare -Wl,-z,relro,-z,now -D_FILE_OFFSET_BITS=64 -L/usr/lib -lcrypto src/fshare.c -Ishared",
#         "file": "src/fshare.c"
#     },
function handleFile() {
    local file=$1
    local directory=$2
    local command=$3
    local of=$4
    local flags=$5

    local baseName=${file##*/}
    local base=${baseName%.*}
    local baseCb=${#base}
    local type=${baseName#*.}

    echo "File: "$file
    echo "  baseName: "$baseName
    echo "  base: "$base
    echo "  baseCb: "$baseCb
    echo "  type: "$type
    echo "directory: "$directory
    echo "command: "$command
    echo "of: "$of
    echo "flags: "$flags
    
    if [[ $type != "c" && $type != "cpp" ]] 
    then
        echo [!] Not a c/c++ file!
        echo -e
        return
    fi

    echo "    {" >> $of
    echo "         \"directory\": \"$directory\"," >> $of
    echo "         \"command\": \"$command\ $file\"," >> $of
    echo "         \"file\": \"$file\"," >> $of
    echo "    }"  >> $of

    # file $file
    echo -e
}

function itDir() {
    local it_dir=$1
    local directory=$2
    local command=$3
    local of=$4
    local flags=$5
    local recursive=$(( flags & FLAG_RECURSIVE ))
    local fifo=(${it_dir})

    echo "it_dir: "$it_dir
    echo "directory: "$directory
    echo "command: "$command
    echo "flags: "${flags}
    echo "  recursive: "$recursive
    echo -e

    while  [ ${#fifo[*]} -gt 0 ]
    do
        local act=${fifo[0]}

        # ${act}/$type does not work
        for file in ${act}/*
        do
            if [[ "${file}" == "./" ]] || [[ "${file}" == "../" ]]
            then
                echo "continue"
                continue
            fi


            if [[ -d "${file}" ]]
            then
                echo "is dir "${file}
                if [[ $recursive == $FLAG_RECURSIVE ]]
                then
                    fifo=( "${fifo[@]}" "${file}" )
                fi
            elif [[ -f "${file}" ]]
            then
                handleFile "${file}" "$directory" "$command" "$of" "$flags"
            else
                echo "something else "${file}
            fi

        done

        fifo=( "${fifo[@]:1}" )
    done
}

echo "[" > $of

itDir "${src_dir}" "${directory}" "${command}" "$of" $flags

echo "]" >> $of
