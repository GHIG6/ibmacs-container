# Runtime Secrets

Create a sibling `secrets/` directory before starting the compose stack:

```bash
mkdir -p secrets
cp /path/to/pcakey.pem secrets/
cp /path/to/pcacert.pem secrets/
cp /path/to/imakey.der secrets/
cp /path/to/rootcerts.txt secrets/
```

Required files:

- `pcakey.pem`: ACS privacy CA private key. It is used by the ACS server to sign AK certificates.
- `pcacert.pem`: ACS privacy CA certificate. It must match `pcakey.pem`.
- `imakey.der`: DER-encoded IMA verification certificate passed to `server -imacert`.
- `rootcerts.txt`: newline-separated EK root certificate files trusted by the server.

`rootcerts.txt` paths are interpreted inside the container. Put the listed certificate files in
`secrets/` and reference them as `/run/acs-secrets/<filename>`.

Example:

```text
/run/acs-secrets/swtpm-localca-rootca-cert.pem
/run/acs-secrets/issuercert.pem
```

This directory documents the required runtime file layout. In production,
provide these files through the deployment platform's secret mechanism or a
local runtime-only `secrets/` directory.
