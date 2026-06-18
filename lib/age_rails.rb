# frozen_string_literal: true

require 'open3'
require 'pathname'
require 'age_rails/version'

# Commit sensitive files encrypted with age and decrypt them at boot.
#
# Convention: a plaintext file `<path>` is stored encrypted as `<path>.age`.
# Recipients (age/SSH public keys allowed to decrypt) live in one project-wide
# file, `config/age.recipients`. The private identity is resolved at decrypt time and
# never committed: AGE_IDENTITY_FILE → /run/secrets/age_key → ~/.age/age.key.
#
# Managed files are discovered by glob (default `config/**/*.age`); override with
# AgeRails.pattern= or the AGE_FILES env var. Examples it handles uniformly:
#   config/master.key.age   -> config/master.key
#   config/database.yml.age -> config/database.yml
module AgeRails
  class Error < StandardError; end

  module_function

  def root
    @root ||= (defined?(Rails) && Rails.respond_to?(:root) && Rails.root) || Pathname.pwd
  end

  def root=(path)
    @root = Pathname.new(path)
  end

  def recipients_path
    root.join(ENV['AGE_RECIPIENTS'] || 'config/age.recipients')
  end

  def pattern
    @pattern || ENV['AGE_FILES'] || 'config/**/*.age'
  end

  def pattern=(glob)
    @pattern = glob
  end

  def age_bin
    ENV['AGE_BIN'] || 'age'
  end

  # Absolute paths of every managed ciphertext file.
  def encrypted_files
    Dir[root.join(pattern).to_s].sort
  end

  # config/foo.yml.age -> config/foo.yml
  def plaintext_path(enc)
    enc.to_s.delete_suffix('.age')
  end

  # First existing identity file, or nil.
  def identity_file
    [ENV['AGE_IDENTITY_FILE'], '/run/secrets/age_key', File.expand_path('~/.age/age.key')]
      .compact.find { |p| File.file?(p) }
  end

  def recipients
    return [] unless File.file?(recipients_path)

    File.readlines(recipients_path, chomp: true)
      .map(&:strip)
      .reject { |l| l.empty? || l.start_with?('#') }
  end

  def decrypt(enc)
    id = identity_file or raise Error, 'no age identity (set AGE_IDENTITY_FILE or create ~/.age/age.key)'
    out, _err, status = Open3.capture3(age_bin, '-d', '-i', id, enc.to_s)
    raise Error, "age failed to decrypt #{enc}" unless status.success?

    out
  end

  # Encrypt a plaintext file -> <path>.age for every recipient. Returns the ciphertext path.
  def encrypt(plaintext_path)
    rcpts = recipients
    raise Error, "no recipients in #{recipients_path}" if rcpts.empty?

    enc = "#{plaintext_path}.age"
    args = [age_bin]
    rcpts.each { |r| args.push('-r', r) }
    args.push('-o', enc)
    _out, err, status = Open3.capture3(*args, stdin_data: File.read(plaintext_path))
    raise Error, "age failed to encrypt #{plaintext_path}: #{err}" unless status.success?

    enc
  end

  # Decrypt every managed *.age to its plaintext sibling unless that sibling
  # already exists (force: true overwrites). No-op when no identity is available.
  # Returns the plaintext paths written.
  def install!(force: false)
    return [] unless identity_file

    encrypted_files.filter_map do |enc|
      target = plaintext_path(enc)
      next if !force && File.exist?(target)

      File.write(target, decrypt(enc))
      File.chmod(0o600, target)
      target
    end
  end

  # Re-encrypt every managed *.age to the current recipients (after editing the list).
  def rekey
    rcpts = recipients
    raise Error, "no recipients in #{recipients_path}" if rcpts.empty?

    encrypted_files.map do |enc|
      data = decrypt(enc)
      args = [age_bin]
      rcpts.each { |r| args.push('-r', r) }
      args.push('-o', enc.to_s)
      _out, err, status = Open3.capture3(*args, stdin_data: data)
      raise Error, "age failed to re-encrypt #{enc}: #{err}" unless status.success?

      enc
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
