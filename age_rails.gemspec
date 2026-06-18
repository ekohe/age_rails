# frozen_string_literal: true

require_relative 'lib/age_rails/version'

Gem::Specification.new do |spec|
  spec.name        = 'age_rails'
  spec.version     = AgeRails::VERSION
  spec.summary     = 'Commit Rails secret files encrypted with age; decrypt them at boot'
  spec.description = <<~DESC
    Keep any sensitive file (config/master.key, config/database.yml, credentials keys, ...)
    in the repo encrypted with age as <path>.age, to per-recipient public keys listed in
    config/age.recipients. A Railtie decrypts every managed *.age back to its plaintext sibling at
    boot, so a fresh checkout or `docker compose up` works without passing secrets around by
    hand. Shells out to the `age` binary (no shared symmetric key; age/SSH recipients).
  DESC
  spec.authors     = ['Ekohe']
  spec.email       = ['dev@ekohe.com']
  spec.license     = 'MIT'
  spec.homepage    = 'https://github.com/ekohe/age_rails'
  spec.metadata    = {
    'source_code_uri' => 'https://github.com/ekohe/age_rails',
    'changelog_uri' => 'https://github.com/ekohe/age_rails/blob/main/CHANGELOG.md',
  }

  spec.files       = Dir['lib/**/*.rb', 'exe/*', 'README.md', 'CHANGELOG.md', 'LICENSE.txt']
  spec.bindir      = 'exe'
  spec.executables = ['age_rails']
  spec.required_ruby_version = '>= 3.0'

  # No runtime gem deps — decryption shells out to the `age` CLI, which must be
  # installed (brew install age / apt-get install age).
end
