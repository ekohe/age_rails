# Changelog

## [0.1.0]

- Initial release.
- Convention: commit any secret file as `<path>.age`; decrypt to its plaintext
  sibling at boot via a Railtie (`config/**/*.age`, configurable).
- Per-recipient age/SSH public keys in `config/age.recipients`; private identity
  resolved from `AGE_IDENTITY_FILE` → `/run/secrets/age_key` → `~/.age/age.key`.
- `age_rails` CLI: `encrypt` / `decrypt` / `rekey` / `edit` / `show` / `gen-key`.
- Shells out to the `age` binary; no runtime gem dependencies.
