# frozen_string_literal: true

# © 2023 SolarWinds Worldwide, LLC. All rights reserved.
#
# Licensed under the Apache License, Version 2.0 (the "License"); you may not use this file except in compliance with the License. You may obtain a copy of the License at:http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software distributed under the License is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied. See the License for the specific language governing permissions and limitations under the License.

require 'set'
require_relative 'support/posix_permission_check'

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

    @@config = {}

    DEFAULT_CONFIG = {
      debug_level: 3,
      tracing_mode: :enabled,
      log_traceId: :never,
      transaction_settings: [],
      trigger_tracing_mode: :enabled,
      tag_sql: false
    }.freeze

    LEGACY_CONFIG_FILE = 'solarwinds_apm_config.rb'

    ##
    # load_config_file
    #
    # Loads the Ruby config file set by ENV['SW_APM_CONFIG_RUBY'], if any.
    # Config will be used in OboeInitOptions but ENV variable has higher priority
    #   e.g. ENV['SW_APM_SERVICE_KEY'] || SolarWindsAPM::Config[:service_key]
    #
    # ENV['SW_APM_CONFIG_RUBY'] must be the absolute path of the config file. If it is relative or can't be found,
    # no other location is probed (fail closed). The file is checked with SolarWindsAPM::PosixPermissionCheck.checked_realpath,
    # and its validated real path is what gets loaded.
    #
    # The Rails initializer config/initializers/solarwinds_apm.rb is never loaded here: Rails loads it, and
    # SolarWindsAPM::Railtie defers the OpenTelemetry initialization until all config/initializers have been loaded.
    #
    def self.load_config_file
      env_path = ENV.fetch('SW_APM_CONFIG_RUBY', '').strip
      if env_path.empty?
        if File.file?(File.join(Dir.pwd, LEGACY_CONFIG_FILE))
          SolarWindsAPM.logger.warn { "[#{name}/#{__method__}] Set SW_APM_CONFIG_RUBY to its absolute path to load it. Legacy file #{LEGACY_CONFIG_FILE} is no longer loaded." }
          return
        end
      else
        config_file = config_file_from_env(env_path)
        load(config_file) if config_file
      end

      set_log_level # sets SolarWindsAPM::Config[:debug_level], SolarWindsAPM.logger.level
    end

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
    #
    def self.print_config
      SolarWindsAPM.logger.debug { "[#{name}/#{__method__}] General configurations list blow:" }
      @@config.each do |k, v|
        SolarWindsAPM.logger.debug do
          "[#{name}/#{__method__}] Config Key/Value: #{k}, #{v.inspect}"
        end
      end
      nil
    end

    ##
    # initialize
    #
    # Initializer method to set everything up with a default configuration (DEFAULT_CONFIG),
    # then apply the SW_APM_CONFIG_RUBY config file.
    # This will be called when require 'solarwinds_apm/config' happen
    #
    def self.initialize
      @@config[:transaction_name] = {}

      update!(DEFAULT_CONFIG.transform_values(&:dup))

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
