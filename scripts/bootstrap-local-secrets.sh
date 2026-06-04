#!/usr/bin/env bash
set -euo pipefail

src="${1:-/root/acs-ubuntu}"
dst="${2:-./secrets}"

mkdir -p "${dst}"

for f in pcakey.pem pcacert.pem imakey.der; do
    if [[ ! -f "${src}/${f}" ]]; then
        echo "ERROR: missing ${src}/${f}" >&2
        exit 2
    fi
    cp "${src}/${f}" "${dst}/${f}"
done

if [[ -d "${src}/certs" ]]; then
    find "${src}/certs" -maxdepth 1 -type f -name '*.pem' -exec cp {} "${dst}/" \;
fi

if [[ -f "${src}/certs/ak_ca_cert_list.txt" ]]; then
    while IFS= read -r cert; do
        [[ -z "${cert}" ]] && continue
        base="$(basename "${cert}")"
        if [[ -f "${src}/certs/${base}" ]]; then
            cp "${src}/certs/${base}" "${dst}/${base}"
        fi
    done < "${src}/certs/ak_ca_cert_list.txt"
fi

{
    for cert in "${dst}"/*.pem; do
        [[ -e "${cert}" ]] || continue
        base="$(basename "${cert}")"
        case "${base}" in
            pcakey.pem|pcacert.pem|cakey.pem|cacert.pem|cakeyecc.pem|cacertecc.pem)
                continue
                ;;
        esac
        echo "/run/acs-secrets/${base}"
    done
} > "${dst}/rootcerts.txt"

echo "Wrote runtime secrets to ${dst}"
echo "Review ${dst}/rootcerts.txt before starting the stack."
