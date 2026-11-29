#!/bin/bash

name=
pos_algorithms="RSA|ED25519"
algorithm=ED25519
bits=4096
days=365
outForm=pem
crt=0
pfx=0
doConvert=0
doCheck=0
subj=
pfxPass=
verbose=0
help=0
usage=0

openssl_bin=openssl

function printUsage() {
    echo "Usage: $0 -n <name> [-a <${pos_algorithms}>] [-b <bits>] [--crt] [--pfx] [--subj <value>] [-p <value>|--nopass] [--days <days>] [-d] [-c] [-t] [-v] [-h]"
    return 0
}

function printHelp() {
    printUsage
    echo ""
    echo "-n, --name Base name of the files to create."
    echo "-a, --algorithm Algorithm: RSA|ED25519. Default: ED25519"
    echo "-b, --bits Bits for RSA. Default: 4096"
    echo "    --crt Create a certificate out of the keys."
    echo "-s, --subj Subject for certificate, e.g. \"/CN=bla\". Default: /CN=<name>."
    echo "    --pfx Create a pfx out of the priv key and cert (implies --crt)."
    echo "-p, --pass Password for pfx. Suppresses prompt."
    echo "    --nopass No password for pfx. Suppresses prompt."
    echo "-d, --days Days the certificate is valid. Default: 365"
    echo "    --der Create DER formatted files. Default is PEM."
    echo "    --pem Create PEM formatted files (default)."
    echo "-c, --convert Convert the created files to the other type (pem<->der)."
    echo "-t, --check Check the created files."
    echo "-v, --verbose Print settings."
    echo "-h, --help Print this."
    return 0
}

function create() {
    echo "Creating ${outForm}"
    echo "============"

    echo "generating private key ${priv_key}"
    if [[ ${algorithm} == "RSA" || ${algorithm} == "rsa" ]];
    then
        "${openssl_bin}" genpkey -algorithm rsa -pkeyopt rsa_keygen_bits:${bits} -outform ${outForm} -out "${priv_key}" || { echo "[e] Generating private key failed."; return 1; }
    elif [[ ${algorithm} == "ED25519" || ${algorithm} == "ed25519" ]];
    then
        "${openssl_bin}" genpkey -algorithm ED25519 -outform ${outForm} -out "${priv_key}" || { echo "[e] Generating private key failed."; return 1; }
    else
        echo "[e] Algorithm not supported!"
        return 1
    fi

    echo "generating public key ${pub_key}"
    "${openssl_bin}" pkey -in "${priv_key}" -inform ${outForm} -pubout -out "${pub_key}" -outform ${outForm} || { echo "[e] Generating public key failed."; return 1; }

    if [[ ${crt} == 1 ]];
    then
        echo "generating self signed certificate ${x509_cert}"
        "${openssl_bin}" req -new -x509 -key "${priv_key}" -keyform ${outForm} -out "${x509_cert}" -outform ${outForm} -days ${days} -subj "${subj}" || { echo "[e] Generating certificate failed."; return 1; }
    fi

    if [[ ${pfx} == 1 ]];
    then
        local -a passout=()
        if [[ ${pfxPass} == "PASS_EMPTY" ]];
        then
            passout=(-passout pass:)
        elif [[ -n ${pfxPass} ]];
        then
            passout=(-passout "pass:${pfxPass}")
        fi

        if [[ ${outForm} == "der" ]];
        then
            echo "[i] Building pfx via temp PEM (pkcs12 cannot read a DER key in openssl 3.x)"
            createTmpPfx "${passout[@]}" || return 1
        else
            "${openssl_bin}" pkcs12 "${passout[@]}" -export -inkey "${priv_key}" -in "${x509_cert}" -out "${pfx_cert}" || { echo "[e] Converting to pfx failed."; return 1; }
        fi
    fi

    return 0
}

function createTmpPfx() {
    local -a passout=("$@")
    local tmp_priv="${name}.~priv.tmp"
    local tmp_crt="${name}.~crt.tmp"
    local rc=0

    "${openssl_bin}" pkey -in "${priv_key}" -inform DER -outform PEM -out "${tmp_priv}" || { echo "[e] Temp priv conversion failed."; rm -f "${tmp_priv}" "${tmp_crt}"; return 1; }
    "${openssl_bin}" x509 -in "${x509_cert}" -inform DER -outform PEM -out "${tmp_crt}" || { echo "[e] Temp cert conversion failed."; rm -f "${tmp_priv}" "${tmp_crt}"; return 1; }
    "${openssl_bin}" pkcs12 "${passout[@]}" -export -inkey "${tmp_priv}" -in "${tmp_crt}" -out "${pfx_cert}" || rc=1

    rm -f "${tmp_priv}" "${tmp_crt}"
    if [[ ${rc} != 0 ]]; then echo "[e] Converting to pfx failed."; fi
    return ${rc}
}

function convert() {
    local otherForm=
    if [[ ${outForm} == "der" ]];
    then 
        otherForm=pem
    fi
    if [[ ${outForm} == "pem" ]];
    then
        otherForm=der
    fi
    if [[ -z ${otherForm} ]]; 
    then
        echo "[e] Invalid input type!"
        return 1 
    fi

    echo ""
    echo "Converting ${outForm} to ${otherForm}"
    echo "====================="

    local priv_ot=${name}.priv.${otherForm}
    local pub_ot=${name}.pub.${otherForm}
    local cert_ot=${name}.cert.${otherForm}

    if [[ ${verbose} == 1 ]];
    then
        echo "priv_key: ${priv_ot}"
        echo "pub_key: ${pub_ot}"
        echo "cert: ${cert_ot}"
        echo ""
    fi

    echo "converting private key"
    "${openssl_bin}" pkey -in "${priv_key}" -inform ${outForm} -outform ${otherForm} -out "${priv_ot}" || { echo "[e] Converting private key to ${otherForm} failed."; return 1; }

    echo "converting public key"
    "${openssl_bin}" pkey -pubin -in "${pub_key}" -inform ${outForm} -pubout -outform ${otherForm} -out "${pub_ot}" || { echo "[e] Converting public key to ${otherForm} failed."; return 1; }

    if [[ ${crt} == 1 ]];
    then
        echo "converting certificate"
        "${openssl_bin}" x509 -inform ${outForm} -in "${x509_cert}" -outform ${otherForm} -out "${cert_ot}" || { echo "[e] Converting certificate to ${otherForm} failed."; return 1; }
    fi

    if [[ ${pfx} == 1 ]];
    then
        echo "[i] pfx already created in create step"
    fi

    return 0
}

function check() {
    local -a passin=()
    if [[ ${pfxPass} == "PASS_EMPTY" ]];
    then
        passin=(-passin pass:)
    elif [[ -n ${pfxPass} ]];
    then
        passin=(-passin "pass:${pfxPass}")
    fi

    echo ""
    echo "Checking"
    echo "========"
    echo "crt : ${crt}"
    echo "pfx : ${pfx}"

    echo ""
    echo "Checking Private key"
    echo "--------------------"
    "${openssl_bin}" pkey -noout -text -in "${priv_key}" -inform ${outForm}
    "${openssl_bin}" pkey -noout -check -in "${priv_key}" -inform ${outForm}

    echo ""
    echo "Checking Public key"
    echo "-------------------"
    "${openssl_bin}" pkey -noout -text -pubin -in "${pub_key}" -inform ${outForm}

    if [[ ${crt} == 1 ]];
    then
        echo ""
        echo "Checking Cert"
        echo "-------------"
        "${openssl_bin}" x509 -noout -text -in "${x509_cert}" -inform ${outForm}
    fi

    if [[ ${pfx} == 1 ]];
    then
        echo ""
        echo "Checking PFX"
        echo "------------"
        "${openssl_bin}" pkcs12 "${passin[@]}" -info -noout -in "${pfx_cert}"
    fi

    return 0
}

while (("$#")); do
    case "$1" in
        -a | --algorithm) 
            algorithm=$2
            shift 2 
            ;;
        -b | --bits)
            bits=$2
            shift 2
            ;;
        -d | --days)
            days=$2
            shift 2
            ;;
        -n | --name)
            name=$2
            shift 2
            ;;
        --crt)
            crt=1
            shift 1
            ;;
        --pfx)
            crt=1
            pfx=1
            shift 1
            ;;
        -s | --subj)
            subj=$2
            shift 2
            ;;
        -p | --pass)
            pfxPass=$2
            shift 2
            ;;
        --nopass)
            pfxPass=PASS_EMPTY
            shift 1
            ;;
        --der)
            outForm=der
            shift 1
            ;;
        --pem)
            outForm=pem;
            shift 1
            ;;
        -c | --convert)
            doConvert=1
            shift 1
            ;;
        -t | --check)
            doCheck=1
            shift 1
            ;;
        -v | --verbose)
            verbose=1
            shift 1
            ;;
        -h | --help)
            help=1
            break
            ;;
        --usage)
            usage=1
            break
            ;;
        *)
            echo "[e] Unknown option: $1" >&2
            exit 1 
            ;;
    esac
done

if [[ ${usage} == 1 ]]; 
then 
    printUsage
    exit $?
fi
if [[ ${help} == 1 ]]; 
then
    printHelp
    exit $?
fi

if [[ ${name} == "" ]]; 
then
    echo "[e] No name given!"
    echo ""
    printHelp
    exit 1
fi

if ! command -v "${openssl_bin}" >/dev/null 2>&1;
then
    echo "[e] openssl not found on PATH."
    exit 1
fi

if [[ -z ${subj} ]];
then 
    subj="/CN=${name}"
fi

priv_key=${name}.priv.${outForm}
pub_key=${name}.pub.${outForm}
x509_cert=${name}.cert.${outForm}
pfx_cert=${name}.pfx

if [[ ${verbose} == 1 ]];
then
    echo "name: ${name}"
    echo "algorithm: ${algorithm}"
    echo "bits: ${bits}"
    echo "days: ${days}"
    echo "outForm: ${outForm}"
    echo "crt: ${crt}"
    echo "pfx: ${pfx}"
    echo "convert: ${doConvert}"
    echo "check: ${doCheck}"
    echo "subj: ${subj}"
    echo "priv_key: ${priv_key}"
    echo "pub_key: ${pub_key}"
    echo "x509_cert: ${x509_cert}"
    echo "pfx_cert: ${pfx_cert}"
    echo ""
fi

create || exit $?

if [[ ${doConvert} == 1 ]];
then
    convert || exit $?
fi

if [[ ${doCheck} == 1 ]];
then
    check
fi

exit 0
