# Migration Notes

## Source Baselines

- IBM TPM simulator: `ibmtpm1682.tar.gz`
- IBM TSS: `ibmtss1.6.0.tar.gz`
- IBM ACS: `ibmacs1658.tar.gz`

The container build downloads these releases and applies local patches.

## Patches

`patches/ibmtss-1.6.0-ima.patch` modifies:

- `utils/imalib.c`
- `utils/imalib.h`

Main behavior changes:

- Adds `IMA_Event_Trace_01()`.
- Extracts SHA256 hash and file path from IMA template data.
- Changes `IMA_Extend()` behavior to extend using SHA256 over template data.

`patches/ibmacs1658-custom.patch` modifies ACS to:

- Add `libibmclient.so` and `libibmserver.so` build targets.
- Add C and Rust FFI entrypoints:
  - `createQuote_ci()`
  - `processQuote_si()`
- Make IMA hash/path extraction available to the server library.
- Increase `dbinit.sql` BIOS log field sizes.
- Add debug output and relax `clientenroll` machine name length.

## Runtime Differences From Original Host Deployment

- MariaDB is a compose service instead of a host package.
- IBM TPM simulator is a compose service instead of a systemd service.
- ACS server reads DB and TPM endpoints from environment variables.
- Apache/PHP pages are not installed.
- CA private keys and certs are mounted under `/run/acs-secrets`.

## Secrets To Carry Over

From the old Ubuntu host, copy equivalent files into `secrets/`:

- `/root/acs/pcakey.pem`
- `/root/acs/pcacert.pem`
- `/root/acs/imakey.der`
- EK root certificates listed by the old `/root/certs/rootcerts.txt`

Update `secrets/rootcerts.txt` so every path points to `/run/acs-secrets/<filename>`.
