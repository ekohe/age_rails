# frozen_string_literal: true

require 'open3'
require 'pathname'
require 'age_rails/version'

# Commit sensitive files encrypted with age and decrypt them at boot.
#
# Convention: a plaintext file `<path>` is stored encrypted as `<path>.age`.
# Recipients (age/SSH public keys allowed to decrypt) live in one project-wide
# file, `config/age.recipients`. The private identity is resolved at decrypt time
# and never committed: AGE_IDENTITY_FILE → /run/secrets/age_key → ~/.age/age.key.
#
# Managed files are discovered by glob (default `config/**/*.age`); override with
# AgeRails.pattern= or the AGE_FILES env var. Examples it handles uniformly:
#   config/master.key.age   -> config/master.key
#   config/database.yml.age -> config/database.yml
module AgeRails
  class Error < StandardError; end

  class << self
    attr_writer :pattern

    # Base directory relative paths resolve against (Rails.root in a Rails app).
    def root
      @root ||= (defined?(Rails) && Rails.respond_to?(:root) && Rails.root) || Pathname.pwd
    end

    def root=(path)
      @root = Pathname.new(path)
    end

    # Glob for the managed ciphertext files (default config/**/*.age).
    def pattern
      @pattern || ENV['AGE_FILES'] || 'config/**/*.age'
    end

    def recipients_path
      root.join(ENV['AGE_RECIPIENTS'] || 'config/age.recipients')
    end

    def age_bin
      ENV['AGE_BIN'] || 'age'
    end

    # Absolute paths of every managed ciphertext file.
    def encrypted_files
      Dir[root.join(pattern).to_s].sort
    end

    def plaintext_path(ciphertext)
      ciphertext.to_s.delete_suffix('.age')
    end

    def ciphertext_path(plaintext)
      "#{plaintext}.age"
    end

    # First existing age identity file, or nil. Never committed.
    def identity_file
      [ENV['AGE_IDENTITY_FILE'], '/run/secrets/age_key', File.expand_path('~/.age/age.key')]
        .compact.find { |path| File.file?(path) }
    end

    # Public keys allowed to decrypt (blank lines and # comments ignored).
    def recipients
      return [] unless File.file?(recipients_path)

      File.readlines(recipients_path, chomp: true)
          .map(&:strip)
          .reject { |line| line.empty? || line.start_with?('#') }
    end

    # Decrypt one ciphertext file and return its plaintext.
    def decrypt(ciphertext)
      identity = identity_file or
        raise Error, 'no age identity (set AGE_IDENTITY_FILE or create ~/.age/age.key)'

      run_age('-d', '-i', identity, ciphertext.to_s, action: "decrypt #{ciphertext}")
    end

    # Encrypt a plaintext file -> <path>.age. Returns the ciphertext path.
    def encrypt(plaintext)
      encrypt_to(File.read(plaintext), ciphertext_path(plaintext))
    end

    # Decrypt every managed *.age to its plaintext sibling, skipping ones that
    # already exist (force: overwrites). No-op without an identity. Returns the
    # plaintext paths written.
    def install!(force: false)
      return [] unless identity_file

      encrypted_files.filter_map do |ciphertext|
        target = plaintext_path(ciphertext)
        next if !force && File.exist?(target)

        File.write(target, decrypt(ciphertext))
        File.chmod(0o600, target)
        target
      end
    end

    # Re-encrypt every managed *.age to the current recipients. Returns the paths.
    def rekey
      encrypted_files.each { |ciphertext| encrypt_to(decrypt(ciphertext), ciphertext.to_s) }
    end

    private

    # Encrypt data to dest for every recipient; returns dest.
    def encrypt_to(data, dest)
      list = recipients
      raise Error, "no recipients in #{recipients_path}" if list.empty?

      run_age(*list.flat_map { |key| ['-r', key] }, '-o', dest, stdin_data: data, action: "encrypt #{dest}")
      dest
    end

    # Invoke the age CLI; raise Error (with stderr) on failure, else return stdout.
    def run_age(*args, action:, stdin_data: nil)
      opts = stdin_data ? { stdin_data: stdin_data } : {}
      out, err, status = Open3.capture3(age_bin, *args, **opts)
      raise Error, "age failed to #{action}: #{err.strip}" unless status.success?

      out
    end
  end
end

# Load the Railtie whenever Rails is available — order-independent (works even if
# this gem is required before rails in the Gemfile). No-op for standalone CLI use.
begin
  require 'age_rails/railtie'
rescue LoadError
  nil
end
