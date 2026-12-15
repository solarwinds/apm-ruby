# frozen_string_literal: true

# © 2023 SolarWinds Worldwide, LLC. All rights reserved.
#
# Licensed under the Apache License, Version 2.0 (the "License"); you may not use this file except in compliance with the License. You may obtain a copy of the License at:http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software distributed under the License is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied. See the License for the specific language governing permissions and limitations under the License.

require 'set'
require_relative 'support/posix_permission_check'
require_relative 'support/yaml_env_substitution'

module SolarWindsAPM
  ##
  # This module exposes a nested configuration hash that can be used to
  # configure and/or modify the functionality of the solarwinds_apm gem.
  #
  # Use SolarWindsAPM::Config.show to view the entire nested hash.
  #
  module Config
    SW_LOG_LEVEL_MAPPING = { -1 => { stdlib: ::Logger::FATAL, otel: 'fatal' },
                             0 => { stdlib: ::Logger::FATAL, otel: 'fatal' },
                             1 => { stdlib: ::Logger::ERROR, otel: 'error' },
                             2 => { stdlib: ::Logger::WARN, otel: 'warn' },
                             3 => { stdlib: ::Logger::INFO, otel: 'info' },
                             4 => { stdlib: ::Logger::DEBUG, otel: 'debug' },
                             5 => { stdlib: ::Logger::DEBUG, otel: 'debug' },
                             6 => { stdlib: ::Logger::DEBUG, otel: 'debug' } }.freeze

    # Log level names of the YAML config file, as :debug_level
    YAML_LOG_LEVELS = { 'fatal' => 0, 'error' => 1, 'warn' => 2, 'info' => 3, 'debug' => 4 }.freeze

    # Nodes of the YAML config file that are used, all others are ignored
    YAML_NODES = [%w[tracer_provider sampler swo_http],
                  %w[distribution solarwinds logging level],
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
      env_path = ENV.fetch('SW_APM_CONFIG_RUBY', '').strip
      if env_path.empty?
        warn_legacy_config_file
      else
        config_file = config_file_from_env(env_path)
        load_yaml_config(config_file) if config_file
      end

      set_log_level # sets SolarWindsAPM::Config[:debug_level], SolarWindsAPM.logger.level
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

      SolarWindsAPM::PosixPermissionCheck.checked_realpath(env_path)
    end

    ##
    # load_yaml_config
    #
    # Reads a YAML config file, expands its environment variable references (e.g. ${SW_APM_SERVICE_KEY})
    # and applies the settings of YAML_NODES.
    #
    def self.load_yaml_config(config_file)
      unless YAML_FILE_EXTENSIONS.include?(File.extname(config_file).downcase)
        SolarWindsAPM.logger.warn { "[#{name}/#{__method__}] The configuration file must be a YAML file with the #{YAML_FILE_EXTENSIONS.join(' or ')} extension: #{config_file}. No configuration is applied." }
        return
      end

      data  = SolarWindsAPM::YamlEnvSubstitution.safe_load(File.read(config_file, encoding: 'UTF-8'))
      nodes = data.is_a?(Hash) ? YAML_NODES.map { |path| data.dig(*path) } : []

      if nodes.compact.empty?
        SolarWindsAPM.logger.warn { "[#{name}/#{__method__}] No supported settings found in #{config_file}. No configuration is applied." }
        return
      end

      sampler, log_level, sql_tag, log_trace_id = nodes
      apply_sampler_config(sampler) unless sampler.nil?
      apply_log_level(log_level) unless log_level.nil?
      self[:tag_sql]     = sql_tag unless sql_tag.nil?
      self[:log_traceId] = { true => :traced, false => :never }.fetch(log_trace_id) { log_trace_id.to_s.to_sym } unless log_trace_id.nil?
    rescue StandardError => e
      # Only log messages known not to quote the file content, which may contain the service key
      reason = e.is_a?(Psych::Exception) || e.is_a?(SolarWindsAPM::YamlEnvSubstitution::InvalidReferenceError) ? e.message : e.class
      SolarWindsAPM.logger.warn { "[#{name}/#{__method__}] Failed to load #{config_file} as YAML: #{reason}. No configuration is applied." }
    end

    def self.set_log_level
      log_level = (ENV['SW_APM_DEBUG_LEVEL'] || SolarWindsAPM::Config[:debug_level] || 3).to_i

      SolarWindsAPM.logger = ::Logger.new(nil) if log_level == -1

      SolarWindsAPM.logger.level = SW_LOG_LEVEL_MAPPING.dig(log_level, :stdlib) || ::Logger::INFO # default log level info
    end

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
    # Default values are applied where each setting is read, e.g. (ENV['SW_APM_DEBUG_LEVEL'] || Config[:debug_level] || 3)
    # This will be called when require 'solarwinds_apm/config' happen
    #
    def self.initialize
      @@config.clear
      @@config[:transaction_name] = {}

      load_config_file

      print_config if SolarWindsAPM.logger.level.zero?
    end

    def self.update!(data)
      data.each do |key, value|
        self[key] = value
      end
    end

    def self.merge!(data)
      update!(data)
    end

    def self.[](key)
      @@config[key.to_sym]
    end

    ##
    # []=
    #
    # Config variable assignment method.  Here we validate and store the
    # assigned value(s) and trigger any secondary action needed.
    # ENV always have higher precedence
    #
    def self.[]=(key, value)
      key = key.to_sym
      @@config[key] = value

      case key
      when :transaction_settings
        compile_settings(value)

      when :trigger_tracing_mode
        enable_disable_config('SW_APM_TRIGGER_TRACING_MODE', key, value, :enabled)

      when :tracing_mode
        enable_disable_config('', key, value, :enabled)

      when :tag_sql
        enable_disable_config('SW_APM_TAG_SQL', key, value, false, bool: true)

      else
        @@config[key.to_sym] = value

      end
    end

    ####### Below are private methods are not customer facing #######

    # Maps the swo_http sampler settings to the keys used by the Ruby config file
    def self.apply_sampler_config(sampler)
      modes = { true => :enabled, false => :disabled }
      service_key, collector, tracing, trigger_tracing, transaction_settings =
        sampler.values_at('service_key', 'collector', 'tracing_enabled', 'trigger_tracing_enabled', 'transaction_settings')

      self[:service_key]          = service_key.to_s unless service_key.nil?
      self[:tracing_mode]         = modes.fetch(tracing, tracing) unless tracing.nil?
      self[:trigger_tracing_mode] = modes.fetch(trigger_tracing, trigger_tracing) unless trigger_tracing.nil?
      self[:transaction_settings] = map_transaction_settings(transaction_settings) unless transaction_settings.nil?

      # The collector has no config key, it is only read from the environment variable
      ENV['SW_APM_COLLECTOR'] = collector.to_s if ENV['SW_APM_COLLECTOR'].to_s.empty? && !collector.nil?
    end
    private_class_method :apply_sampler_config

    def self.apply_log_level(log_level)
      debug_level = YAML_LOG_LEVELS[log_level.to_s.downcase]
      if debug_level
        self[:debug_level] = debug_level
      else
        SolarWindsAPM.logger.warn { "[#{name}/#{__method__}] Logging level must be #{YAML_LOG_LEVELS.keys.join('/')} (current setting is #{log_level}). It is ignored." }
      end
    end
    private_class_method :apply_log_level

    # e.g. { 'tracing' => 'disabled', 'regex' => '/.*health.*/' } to { tracing: :disabled, regexp: '.*health.*' }
    # The enclosing slashes are regex delimiters, not part of the pattern.
    def self.map_transaction_settings(settings)
      Array(settings).grep(Hash).map do |setting|
        { tracing: setting.fetch('tracing', 'disabled').to_s.to_sym,
          regexp: setting['regex'].to_s.sub(%r{\A/(.*)/\z}m, '\1') }
      end
    end
    private_class_method :map_transaction_settings

    def self.compile_settings(settings)
      if !settings.is_a?(Array) || settings.empty?
        reset_regexps
        return
      end

      # `tracing: disabled` is the default; below only separate the enabled and disabled settings
      result = settings.each_with_object({ enabled: [], disabled: [] }) do |setting, acc|
        if setting[:tracing] == :enabled
          acc[:enabled] << setting
        elsif !setting.key?(:tracing) || setting[:tracing] == :disabled
          acc[:disabled] << setting
        end
      end

      enabled = result[:enabled]
      disabled = result[:disabled]

      SolarWindsAPM::Config[:enabled_regexps] = compile_regexp(enabled)
      SolarWindsAPM::Config[:disabled_regexps] = compile_regexp(disabled)
    end
    private_class_method :compile_settings

    def self.compile_regexp(settings)
      regexp_regexp = compile_settings_regexp(settings)
      regexps       = [regexp_regexp].flatten.compact
      regexps.empty? ? nil : regexps
    end
    private_class_method :compile_regexp

    def self.compile_settings_regexp(value)
      regexps = value.select do |v|
        v.key?(:regexp) &&
          !(v[:regexp].is_a?(String) && v[:regexp].empty?) &&
          !(v[:regexp].is_a?(Regexp) && v[:regexp].inspect == '//')
      end

      regexps.map! do |v|
        v[:regexp].is_a?(String) ? Regexp.new(v[:regexp], v[:opts]) : Regexp.new(v[:regexp])
      rescue StandardError => e
        SolarWindsAPM.logger.warn do
          "[#{name}/#{__method__}] Problem compiling transaction_settings item #{v}, will ignore. Error: #{e.message}"
        end
        nil
      end
      regexps.keep_if { |v| !v.nil? }
      regexps.empty? ? nil : regexps
    end
    private_class_method :compile_settings_regexp

    def self.reset_regexps
      SolarWindsAPM::Config[:enabled_regexps] = nil
      SolarWindsAPM::Config[:disabled_regexps] = nil
    end
    private_class_method :reset_regexps
  end
end

SolarWindsAPM::Config.initialize
