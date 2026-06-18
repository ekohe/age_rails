# age_rails

Keep sensitive files in the repo **encrypted with [age](https://github.com/FiloSottile/age)**
and decrypt them at boot. Works for any file — `config/master.key`,
`config/database.yml`, credentials keys, service-account JSON — not just one.

## Convention

- A plaintext file `<path>` is committed encrypted as `<path>.age`.
- Recipients (age/SSH public keys allowed to decrypt) live in one project file,
  `config/age.recipients`. The private key (`~/.age/age.key`) is never committed.
- A Railtie decrypts every managed `*.age` to its plaintext sibling **before Rails
  reads its config**, skipping any whose plaintext already exists. No-op when no
  age identity is present (e.g. CI/prod that injects secrets another way).

Managed files default to `config/**/*.age` (override via `AgeRails.pattern=` or the
`AGE_FILES` env var). Identity resolution: `AGE_IDENTITY_FILE` → `/run/secrets/age_key`
→ `~/.age/age.key`.

## Install

```ruby
# Gemfile
gem 'age_rails', git: 'git@gitlab.ekohe.com:ekohe/age_rails.git', tag: 'v0.1.0'
```

Requires the `age` binary (`brew install age` / `apt-get install -y age`) wherever
Rails boots (dev machines and any image).

## Usage

A single CLI, `age_rails` (run via Bundler — no extra setup):

```bash
bundle exec age_rails gen-key                   # create ~/.age/age.key, print your public key
# a maintainer adds your key to config/age.recipients, then:
bundle exec age_rails rekey                     # re-encrypt all *.age to the updated list

bundle exec age_rails encrypt config/master.key    # encrypt a file -> config/master.key.age
bundle exec age_rails encrypt config/database.yml  # any file, same way (positional, no brackets)
bundle exec age_rails edit config/database.yml     # decrypt -> $EDITOR -> re-encrypt
bundle exec age_rails decrypt                       # decrypt every config/**/*.age (-f to overwrite)
bundle exec age_rails show config/master.key        # print one decrypted file
```

Prefer typing just `age`? Add a personal shell alias (not committed, won't shadow
the real age binary): `alias age='bundle exec age_rails'`.

At boot the Railtie decrypts automatically, so apps and `docker compose up` need no
command at all — the CLI is only for managing the encrypted files.

## Docker

Install `age` in the image and mount the identity read-only; the Railtie decrypts
at boot:

```yaml
services:
  web:
    volumes:
      - ${HOME}/.age/age.key:/run/secrets/age_key:ro
```

## Notes

- Commit only `<path>.age` + `config/age.recipients`; keep plaintext (`<path>`) gitignored.
- CI/prod: inject secrets directly (e.g. `RAILS_MASTER_KEY` as a CI variable); the
  Railtie skips files whose plaintext/identity is absent.
- Removing someone from `config/age.recipients` + `age:rekey` blocks *future* secrets;
  rotate the underlying secret to revoke access to what they already saw.
