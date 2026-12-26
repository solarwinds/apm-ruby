# frozen_string_literal: true

# © 2023 SolarWinds Worldwide, LLC. All rights reserved.
#
# Licensed under the Apache License, Version 2.0 (the "License"); you may not use this file except in compliance with the License. You may obtain a copy of the License at:http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software distributed under the License is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied. See the License for the specific language governing permissions and limitations under the License.

require 'set'
require 'opentelemetry-api'
require_relative 'support/posix_permission_check'
require_relative 'support/yaml_env_substitution'

module SolarWindsAPM
  ##
  # This module holds the settings loaded from the configuration file set by SW_APM_CONFIG_RUBY.
  # Settings are read-only for applications, e.g. SolarWindsAPM::Config[:tracing_mode];
  # use environment variables or the configuration file to change them.
  #
  module Config
    LOG_LEVELS = { 'fatal' => ::Logger::FATAL, 'error' => ::Logger::ERROR, 'warn' => ::Logger::WARN,
                   'info' => ::Logger::INFO, 'debug' => ::Logger::DEBUG }.freeze

    # Nodes of the YAML config file that are used, all others are ignored
    YAML_NODES = [%w[tracer_provider sampler swo_http],
                  %w[log_level],
                  %w[instrumentation/development ruby swo_db sql_tag],
                  %w[instrumentation/development ruby swo_logger log_traceId]].freeze

    YAML_FILE_EXTENSIONS = %w[.yaml .yml].freeze

    @@config = {}

    LEGACY_CONFIG_FILE = 'solarwinds_apm_config.rb'

    ##
    # load_config_file
    #
    # Loads the YAML config file set by ENV['SW_APM_CONFIG_RUBY'], if any.
    # Config will be used in OboeInitOptions but ENV variable has higher priority
    #   e.g. ENV['SW_APM_SERVICE_KEY'] || SolarWindsAPM::Config[:service_key]
    #
    # ENV['SW_APM_CONFIG_RUBY'] must be the absolute path of a YAML (.yaml or .yml) config file.
    # If it is relative or can't be found, no other location is probed (fail closed).
    # The file is checked with SolarWindsAPM::PosixPermissionCheck.checked_realpath,
    # and its validated real path is what gets loaded.
    #
    def self.load_config_file
      @yaml_log_level = nil
      env_path = ENV.fetch('SW_APM_CONFIG_RUBY', '').strip
      if env_path.empty?
        warn_legacy_config_file
      else
        config_file = config_file_from_env(env_path)
        load_yaml_config(config_file) if config_file
      end

      set_log_level
    end

    def self.warn_legacy_config_file
      return unless File.file?(File.join(Dir.pwd, LEGACY_CONFIG_FILE))

      SolarWindsAPM.logger.warn { "[#{name}/load_config_file] Set SW_APM_CONFIG_RUBY to the absolute path of a YAML file to load it. Legacy file #{LEGACY_CONFIG_FILE} is no longer loaded." }
    end
    private_class_method :warn_legacy_config_file

    def self.config_file_from_env(env_path)
      unless File.absolute_path?(env_path)
        SolarWindsAPM.logger.warn { "[#{name}/#{__method__}] SW_APM_CONFIG_RUBY must be the absolute path of the configuration file (current setting is #{env_path}). No configuration file will be loaded." }
        return
      end

      unless File.file?(env_path)
        SolarWindsAPM.logger.warn { "[#{name}/#{__method__}] Could not find the configuration file set by the SW_APM_CONFIG_RUBY environment variable: #{env_path}. No configuration file will be loaded." }
        return
      end

      unless YAML_FILE_EXTENSIONS.include?(File.extname(env_path).downcase)
        SolarWindsAPM.logger.warn { "[#{name}/#{__method__}] The configuration file must be a YAML file with the #{YAML_FILE_EXTENSIONS.join(' or ')} extension: #{env_path}. No configuration is applied." }
        return
      end

      SolarWindsAPM::PosixPermissionCheck.checked_realpath(env_path)
    end

    ##
    # load_yaml_config
    #
    # Reads a YAML config file, expands its environment variable references (e.g. ${SW_APM_SERVICE_KEY})
    # and applies the settings of YAML_NODES.
    #
    def self.load_yaml_config(config_file)
      data  = SolarWindsAPM::YamlEnvSubstitution.safe_load(File.read(config_file, encoding: 'UTF-8'))
      nodes = data.is_a?(Hash) ? YAML_NODES.map { |path| data.dig(*path) } : []

      if nodes.compact.empty?
        SolarWindsAPM.logger.warn { "[#{name}/#{__method__}] No supported settings found in #{config_file}. No configuration is applied." }
        return
      end

      sampler, log_level, sql_tag, log_trace_id = nodes
      apply_sampler_config(sampler) unless sampler.nil?
      @yaml_log_level = log_level unless log_level.nil?
      store_config(:tag_sql, sql_tag) unless sql_tag.nil?
      store_config(:log_traceId, { true => :traced, false => :never }.fetch(log_trace_id) { log_trace_id.to_s.to_sym }) unless log_trace_id.nil?
    rescue StandardError => e
      # Only log messages known not to quote the file content, which may contain the service key
      reason = e.class
      SolarWindsAPM.logger.warn { "[#{name}/#{__method__}] Failed to load #{config_file} as YAML: #{reason}. No configuration is applied." }
    end
    private_class_method :load_yaml_config

    def self.set_log_level
      env_level = ENV.fetch('OTEL_LOG_LEVEL', '')
      raw_level = env_level.empty? ? @yaml_log_level : env_level
      log_level = raw_level.nil? ? 'info' : raw_level.to_s.downcase
      unless LOG_LEVELS.key?(log_level)
        SolarWindsAPM.logger.warn { "[#{name}/#{__method__}] Log level must be #{LOG_LEVELS.keys.join('/')}. Using info." }
        log_level = 'info'
      end

      SolarWindsAPM.logger.level = LOG_LEVELS.fetch(log_level)
      apply_otel_log_level(log_level)
    end

    def self.apply_otel_log_level(log_level)
      # OpenTelemetry reads OTEL_LOG_LEVEL only when creating its logger, which may already exist.
      # Declarative configuration can replace this when it applies log_level to existing loggers.
      original_env = ENV.fetch('OTEL_LOG_LEVEL', nil)
      ENV['OTEL_LOG_LEVEL'] = log_level
      otel_logger = ::OpenTelemetry.logger
      if otel_logger.respond_to?(:level=)
        otel_logger.level = LOG_LEVELS.fetch(log_level)
      else
        SolarWindsAPM.logger.warn { "[#{name}/#{__method__}] OpenTelemetry logger does not support setting its log level." }
      end
    ensure
      ENV['OTEL_LOG_LEVEL'] = original_env
    end
    private_class_method :apply_otel_log_level

    # e.g. enable_disable_config('STRING', :key, value, false, bool: true)
    def self.enable_disable_config(env_var, key, value, default, bool: false)
      raw_env_value  = ENV.fetch(env_var, '')
      env_value      = raw_env_value.downcase
      valid_env_values = bool ? %w[true false] : %w[enabled disabled]

      if !env_var.empty? && valid_env_values.include?(env_value)
        value = bool ? true?(env_value) : env_value.to_sym
      elsif !env_var.empty? && !raw_env_value.empty?
        SolarWindsAPM.logger.warn do
          "[#{name}/#{__method__}] #{env_var} must be #{valid_env_values.join('/')} (current setting is #{raw_env_value}). Using default value: #{default}."
        end
        return @@config[key] = default
      end

      # Validate final value efficiently
      valid = bool ? boolean?(value) : symbol?(value)

      unless valid
        SolarWindsAPM.logger.warn do
          "[#{name}/#{__method__}] :#{key} must be #{valid_env_values.join('/')}. Using default value: #{default}."
        end
        return @@config[key] = default
      end

      @@config[key] = value
    end
    private_class_method :enable_disable_config

    def self.true?(obj)
      obj.to_s.casecmp('true').zero?
    end

    def self.boolean?(obj)
      [true, false].include?(obj)
    end

    def self.symbol?(obj)
      %i[enabled disabled].include?(obj)
    end

    ##
    # print_config
    #
    # print configurations one per line
    # to create an output similar to the content of the config file
    # The service key holds the API token, so its value is never logged
    #
    def self.print_config
      SolarWindsAPM.logger.debug { "[#{name}/#{__method__}] General configurations list blow:" }
      @@config.each do |k, v|
        value = k == :service_key && !v.to_s.empty? ? '[REDACTED]' : v.inspect
        SolarWindsAPM.logger.debug do
          "[#{name}/#{__method__}] Config Key/Value: #{k}, #{value}"
        end
      end
      nil
    end

    ##
    # initialize
    #
    # Initializer method to reset the configuration, then apply the SW_APM_CONFIG_RUBY config file.
    # Default values are applied where each setting is read.
    # This will be called when require 'solarwinds_apm/config' happen
    #
    def self.initialize
      @@config.clear
      load_config_file
      print_config if SolarWindsAPM.logger.level.zero?
    end

    def self.[](key)
      @@config[key.to_sym]
    end

    ##
    # The former setters are kept so that applications still calling them don't fail.
    # They change nothing and only log a warning, without the values, which may include the service key.
    #
    def self.[]=(_key, _value)
      SolarWindsAPM.logger.warn { 'SolarWindsAPM::Config[]= is not used. Use environment variables or the configuration file set by SW_APM_CONFIG_RUBY instead.' }
    end

    def self.update!(_data)
      SolarWindsAPM.logger.warn { 'SolarWindsAPM::Config.update! is not used. Use environment variables or the configuration file set by SW_APM_CONFIG_RUBY instead.' }
    end

    def self.merge!(_data)
      SolarWindsAPM.logger.warn { 'SolarWindsAPM::Config.merge! is not used. Use environment variables or the configuration file set by SW_APM_CONFIG_RUBY instead.' }
    end

    ##
    # store_config
    #
    # Validates and stores a setting from the configuration file, and triggers any secondary action needed.
    # ENV always have higher precedence
    # The value is frozen, nested values included, so that settings read through SolarWindsAPM::Config[]
    # can't be changed in place, e.g. SolarWindsAPM::Config[:transaction_settings].clear raises FrozenError.
    #
    def self.store_config(key, value)
      key = key.to_sym
      @@config[key] = deep_freeze(value)

      case key
      when :transaction_settings
        compile_settings(value)
      when :trigger_tracing_mode
        enable_disable_config('SW_APM_TRIGGER_TRACING_MODE', key, value, :enabled)
      when :tracing_mode
        enable_disable_config('', key, value, :enabled)
      when :tag_sql
        enable_disable_config('SW_APM_TAG_SQL', key, value, false, bool: true)
      end
    end
    private_class_method :store_config

    # Maps the swo_http sampler settings to the keys used by the Ruby config file
    def self.apply_sampler_config(sampler)
      modes = { true => :enabled, false => :disabled }
      service_key, collector, tracing, trigger_tracing, transaction_settings =
        sampler.values_at('service_key', 'collector', 'tracing_enabled', 'trigger_tracing_enabled', 'transaction_settings')

      store_config(:service_key, service_key.to_s) unless service_key.nil?
      store_config(:tracing_mode, modes.fetch(tracing, tracing)) unless tracing.nil?
      store_config(:trigger_tracing_mode, modes.fetch(trigger_tracing, trigger_tracing)) unless trigger_tracing.nil?
      unless transaction_settings.nil?
        # Entries that are not rules are nil here, so that warnings report the positions of the YAML file
        settings = map_transaction_settings(transaction_settings)
        @@config[:transaction_settings] = deep_freeze(settings.compact)
        compile_settings(settings, skip_nil: true)
      end

      # The collector has no config key, it is only read from the environment variable
      ENV['SW_APM_COLLECTOR'] = collector.to_s if ENV['SW_APM_COLLECTOR'].to_s.empty? && !collector.nil?
    end
    private_class_method :apply_sampler_config

    # e.g. { 'tracing' => 'disabled', 'regex' => '/.*health.*/' } to { tracing: :disabled, regexp: '.*health.*' }
    # The enclosing slashes are regex delimiters, not part of the pattern.
    def self.map_transaction_settings(settings)
      Array(settings).map do |setting|
        next unless setting.is_a?(Hash)

        tracing = setting['tracing'].to_s
        { tracing: tracing.empty? ? :disabled : tracing.to_sym,
          regexp: setting['regex'].to_s.sub(%r{\A/(.*)/\z}m, '\1') }
      end
    end
    private_class_method :map_transaction_settings

    def self.compile_settings(settings, skip_nil: false)
      if !settings.is_a?(Array) || settings.empty?
        reset_regexps
        return
      end

      # `tracing: disabled` is the default for missing, nil and empty values; other unsupported values are ignored
      result = settings.each.with_index(1).each_with_object({ enabled: [], disabled: [] }) do |(setting, position), acc|
        next if skip_nil && setting.nil?

        if setting[:tracing] == :enabled
          acc[:enabled] << [setting, position]
        elsif setting[:tracing].to_s.empty? || setting[:tracing] == :disabled
          acc[:disabled] << [setting, position]
        else
          # The values are not logged, they may hold a credential expanded from an environment variable
          SolarWindsAPM.logger.warn { "[#{name}/#{__method__}] Ignoring transaction_settings rule #{position}: tracing must be enabled/disabled." }
        end
      end

      @@config[:enabled_regexps] = deep_freeze(compile_regexp(result[:enabled]))
      @@config[:disabled_regexps] = deep_freeze(compile_regexp(result[:disabled]))
    end
    private_class_method :compile_settings

    # Freezes the value and, for arrays and hashes, every value they hold. Returns the value.
    def self.deep_freeze(value)
      case value
      when Hash then value.each { |k, v| [k, v].each { |item| deep_freeze(item) } }
      when Array then value.each { |v| deep_freeze(v) }
      end
      value.freeze
    end
    private_class_method :deep_freeze

    def self.compile_regexp(settings)
      regexp_regexp = compile_settings_regexp(settings)
      regexps       = [regexp_regexp].flatten.compact
      regexps.empty? ? nil : regexps
    end
    private_class_method :compile_regexp

    # value is a list of [setting, position] pairs, the position is only used to report invalid settings
    def self.compile_settings_regexp(value)
      regexps = value.select do |v, _position|
        v.key?(:regexp) &&
          !(v[:regexp].is_a?(String) && v[:regexp].empty?) &&
          !(v[:regexp].is_a?(Regexp) && v[:regexp].inspect == '//')
      end

      regexps.map! do |v, position|
        v[:regexp].is_a?(String) ? Regexp.new(v[:regexp], v[:opts]) : Regexp.new(v[:regexp])
      rescue StandardError => e
        # The error message quotes the pattern, which may hold a credential expanded from an environment variable
        SolarWindsAPM.logger.warn { "[#{name}/#{__method__}] Ignoring transaction_settings rule #{position}: problem compiling its regular expression (#{e.class})." }
        nil
      end
      regexps.keep_if { |v| !v.nil? }
      regexps.empty? ? nil : regexps
    end
    private_class_method :compile_settings_regexp

    def self.reset_regexps
      @@config[:enabled_regexps] = nil
      @@config[:disabled_regexps] = nil
    end
    private_class_method :reset_regexps
  end
end

SolarWindsAPM::Config.initialize
