# frozen_string_literal: true

require 'rails/railtie'

module AgeRails
  # Decrypts every managed *.age to its plaintext sibling before Rails reads its
  # configuration/credentials, so a checkout or `docker compose up` boots without
  # the plaintext secrets present. Skips files whose plaintext already exists; a
  # no-op when no age identity is available. Decryption shells out to `age`.
  class Railtie < Rails::Railtie
    config.before_configuration do
      AgeRails.root = Rails.root
      written = AgeRails.install!
      unless written.empty?
        rel = written.map { |f| Pathname(f).relative_path_from(Rails.root) }.join(', ')
        warn "[age_rails] decrypted #{written.size} file(s): #{rel}"
      end
    rescue AgeRails::Error => e
      warn "[age_rails] #{e.message} — continuing without it"
    end
  end
end
