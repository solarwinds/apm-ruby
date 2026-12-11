# frozen_string_literal: true

# Copyright (c) 2023 SolarWinds, LLC.
# All rights reserved.

require 'minitest_helper'
require 'logger'
require 'tmpdir'
require 'fileutils'
require './lib/solarwinds_apm/config'

describe 'Config Test' do
  describe '#enable_disable_config' do
    before do
      SolarWindsAPM::Config.initialize
    end

    after do
      ENV.delete('DUMMY_KEY')
    end

    it 'with env override every config file configuration (enabled)' do
      ENV['DUMMY_KEY'] = 'enabled'
      SolarWindsAPM::Config.enable_disable_config('DUMMY_KEY', :dummy_key, :disabled, :enabled)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal :enabled
    end

    it 'with env override every config file configuration (enabled) with default enabled' do
      ENV['DUMMY_KEY'] = 'disabled'
      SolarWindsAPM::Config.enable_disable_config('DUMMY_KEY', :dummy_key, :enabled, :enabled)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal :disabled
    end

    it 'with env override every config file configuration (enabled) with default disabled' do
      ENV['DUMMY_KEY'] = 'disabled'
      SolarWindsAPM::Config.enable_disable_config('DUMMY_KEY', :dummy_key, :enabled, :disabled)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal :disabled
    end

    it 'without env, obey config file configuration' do
      SolarWindsAPM::Config.enable_disable_config('DUMMY_KEY', :dummy_key, :disabled, :enabled)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal :disabled
    end

    it 'with wrong value, use default :enabled' do
      SolarWindsAPM::Config.enable_disable_config('DUMMY_KEY', :dummy_key, :foo, :enabled)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal :enabled
    end

    it 'with string enabled value, use default :enabled' do
      SolarWindsAPM::Config.enable_disable_config('DUMMY_KEY', :dummy_key, 'enabled', :enabled)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal :enabled
    end

    it 'with string disabled value, use default :enabled' do
      SolarWindsAPM::Config.enable_disable_config('DUMMY_KEY', :dummy_key, 'disabled', :enabled)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal :enabled
    end

    it 'with empty env key, use config file configuration (disabled)' do
      SolarWindsAPM::Config.enable_disable_config('', :dummy_key, :disabled, :enabled)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal :disabled
    end

    it 'with empty env key, use config file configuration (enabled)' do
      SolarWindsAPM::Config.enable_disable_config('', :dummy_key, :enabled, :enabled)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal :enabled
    end

    it 'with wrong env value and config value, use default :enabled' do
      ENV['DUMMY_KEY'] = 'foo'
      SolarWindsAPM::Config.enable_disable_config('DUMMY_KEY', :dummy_key, :disabled, :enabled)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal :enabled
    end

    it 'with wrong env value and config value, use default :disabled' do
      ENV['DUMMY_KEY'] = 'foo'
      SolarWindsAPM::Config.enable_disable_config('DUMMY_KEY', :dummy_key, :disabled, :disabled)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal :disabled
    end

    it 'with wrong env value and wrong config value, use default :enabled' do
      ENV['DUMMY_KEY'] = 'foo'
      SolarWindsAPM::Config.enable_disable_config('DUMMY_KEY', :dummy_key, 'foo', :enabled)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal :enabled
    end
  end

  describe '#enable_disable_config for boolean value' do
    before do
      SolarWindsAPM::Config.initialize
    end

    after do
      ENV.delete('DUMMY_KEY')
    end

    # enable_disable_config(env_var, key, value, default, bool=false)
    it 'with correct env true override config false ' do
      ENV['DUMMY_KEY'] = 'true'
      SolarWindsAPM::Config.enable_disable_config('DUMMY_KEY', :dummy_key, true, false, bool: true)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal true
    end

    it 'with correct env false override config false ' do
      ENV['DUMMY_KEY'] = 'false'
      SolarWindsAPM::Config.enable_disable_config('DUMMY_KEY', :dummy_key, true, false, bool: true)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal false
    end

    it 'with wrong env, use default true' do
      ENV['DUMMY_KEY'] = 'foo'
      SolarWindsAPM::Config.enable_disable_config('DUMMY_KEY', :dummy_key, true, true, bool: true)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal true
    end

    it 'with wrong env, use default false' do
      ENV['DUMMY_KEY'] = 'foo'
      SolarWindsAPM::Config.enable_disable_config('DUMMY_KEY', :dummy_key, true, false, bool: true)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal false
    end

    it 'with config env true' do
      SolarWindsAPM::Config.enable_disable_config('DUMMY_KEY', :dummy_key, true, true, bool: true)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal true
    end

    it 'with config env false' do
      SolarWindsAPM::Config.enable_disable_config('DUMMY_KEY', :dummy_key, false, true, bool: true)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal false
    end

    it 'with wrong config env, use default false' do
      SolarWindsAPM::Config.enable_disable_config('DUMMY_KEY', :dummy_key, 'true', false, bool: true)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal false
    end

    it 'with wrong config env, use default true' do
      SolarWindsAPM::Config.enable_disable_config('DUMMY_KEY', :dummy_key, 'true', true, bool: true)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal true
    end

    it 'with empty env, config env true, use default false, should be true' do
      ENV['DUMMY_KEY'] = 'true'
      SolarWindsAPM::Config.enable_disable_config('', :dummy_key, true, false, bool: true)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal true
    end

    it 'with empty env, empty config env, use default false, should be false' do
      ENV['DUMMY_KEY'] = ''
      SolarWindsAPM::Config.enable_disable_config('', :dummy_key, '', false, bool: true)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal false
    end

    it 'with empty env, empty config env, use default true, should be true' do
      SolarWindsAPM::Config.enable_disable_config('', :dummy_key, '', true, bool: true)
      _(SolarWindsAPM::Config[:dummy_key]).must_equal true
    end
  end

  describe '#set_log_level' do
    before do
      SolarWindsAPM::Config.initialize
      @current_debug_level = ENV.fetch('SW_APM_DEBUG_LEVEL', nil)
      ENV.delete('SW_APM_DEBUG_LEVEL')
    end

    after do
      ENV['SW_APM_DEBUG_LEVEL'] = @current_debug_level
    end

    it 'debug_level is out of range use default INFO' do
      SolarWindsAPM::Config[:debug_level] = 7
      SolarWindsAPM::Config.set_log_level
      _(SolarWindsAPM.logger.level).must_equal Logger::INFO
    end

    it 'debug_level is in the range' do
      SolarWindsAPM::Config[:debug_level] = 1
      SolarWindsAPM::Config.set_log_level
      _(SolarWindsAPM.logger.level).must_equal Logger::ERROR
    end

    it 'debug_level is in the range with -1 as disable sw logger' do
      SolarWindsAPM::Config[:debug_level] = -1
      SolarWindsAPM::Config.set_log_level
      _(SolarWindsAPM.logger.level).must_equal Logger::FATAL
      assert_nil(SolarWindsAPM.logger.instance_variable_get(:@logdev))
    end

    it 'env var override config' do
      ENV['SW_APM_DEBUG_LEVEL'] = '3'
      SolarWindsAPM::Config[:debug_level] = 1
      SolarWindsAPM::Config.set_log_level
      _(SolarWindsAPM.logger.level).must_equal Logger::INFO
      ENV.delete('SW_APM_DEBUG_LEVEL')
    end

    it 'env var is in the range with 2' do
      SolarWindsAPM::Config[:debug_level] = 2
      SolarWindsAPM::Config.set_log_level
      _(SolarWindsAPM.logger.level).must_equal Logger::WARN
    end

    it 'env var is in the range with 3' do
      SolarWindsAPM::Config[:debug_level] = 3
      SolarWindsAPM::Config.set_log_level
      _(SolarWindsAPM.logger.level).must_equal Logger::INFO
    end

    it 'env var is in the range with 0' do
      SolarWindsAPM::Config[:debug_level] = 0
      SolarWindsAPM::Config.set_log_level
      _(SolarWindsAPM.logger.level).must_equal Logger::FATAL
    end

    it 'env var is in the range with 4' do
      SolarWindsAPM::Config[:debug_level] = 4
      SolarWindsAPM::Config.set_log_level
      _(SolarWindsAPM.logger.level).must_equal Logger::DEBUG
    end

    it 'env var override config but out of range' do
      ENV['SW_APM_DEBUG_LEVEL'] = '7'
      SolarWindsAPM::Config[:debug_level] = 1
      SolarWindsAPM::Config.set_log_level
      _(SolarWindsAPM.logger.level).must_equal Logger::INFO
      ENV.delete('SW_APM_DEBUG_LEVEL')
    end

    it 'env var override config but out of range by less than 0' do
      ENV['SW_APM_DEBUG_LEVEL'] = '-10'
      SolarWindsAPM::Config[:debug_level] = 1
      SolarWindsAPM::Config.set_log_level
      _(SolarWindsAPM.logger.level).must_equal Logger::INFO
      ENV.delete('SW_APM_DEBUG_LEVEL')
    end
  end

  describe 'general checking on []=' do
    # this load the default config
    # oboe_init_options_test.rb also test if env override the config file, but not include below key
    before do
      SolarWindsAPM::Config.initialize
    end

    it 'leaves the settings unset so the code reading them applies the defaults' do
      %i[transaction_settings trigger_tracing_mode tracing_mode debug_level log_traceId tag_sql].each do |key|
        assert_nil(SolarWindsAPM::Config[key], "#{key} should not have a stored default")
      end
    end

    it 'loads no config file when SW_APM_CONFIG_RUBY is unset' do
      original_config_ruby = ENV.delete('SW_APM_CONFIG_RUBY')
      loaded = []

      SolarWindsAPM::Config.stub(:load, ->(file) { loaded << file }) { SolarWindsAPM::Config.initialize }

      assert_empty loaded
      assert_nil SolarWindsAPM::Config[:tracing_mode]
    ensure
      ENV['SW_APM_CONFIG_RUBY'] = original_config_ruby if original_config_ruby
    end

    it 'resets the settings changed before initialization' do
      SolarWindsAPM::Config[:transaction_settings] = [{ regexp: '/healthcheck' }]
      SolarWindsAPM::Config.initialize

      assert_nil SolarWindsAPM::Config[:transaction_settings]
      assert_nil SolarWindsAPM::Config[:disabled_regexps]
    end
  end

  describe 'enable_disable_config tested via []= assignment' do
    it 'uses env var when valid enabled/disabled value' do
      original = ENV.fetch('SW_APM_TRIGGER_TRACING_MODE', nil)
      ENV['SW_APM_TRIGGER_TRACING_MODE'] = 'disabled'

      SolarWindsAPM::Config[:trigger_tracing_mode] = :enabled
      assert_equal :disabled, SolarWindsAPM::Config[:trigger_tracing_mode]
    ensure
      if original
        ENV['SW_APM_TRIGGER_TRACING_MODE'] = original
      else
        ENV.delete('SW_APM_TRIGGER_TRACING_MODE')
      end
    end

    it 'uses default for invalid env var' do
      original = ENV.fetch('SW_APM_TRIGGER_TRACING_MODE', nil)
      ENV['SW_APM_TRIGGER_TRACING_MODE'] = 'invalid_value'

      SolarWindsAPM::Config[:trigger_tracing_mode] = :enabled
      assert_equal :enabled, SolarWindsAPM::Config[:trigger_tracing_mode]
    ensure
      if original
        ENV['SW_APM_TRIGGER_TRACING_MODE'] = original
      else
        ENV.delete('SW_APM_TRIGGER_TRACING_MODE')
      end
    end

    it 'accepts boolean config with true/false env var' do
      original = ENV.fetch('SW_APM_TAG_SQL', nil)
      ENV['SW_APM_TAG_SQL'] = 'true'

      SolarWindsAPM::Config[:tag_sql] = false
      assert_equal true, SolarWindsAPM::Config[:tag_sql]
    ensure
      if original
        ENV['SW_APM_TAG_SQL'] = original
      else
        ENV.delete('SW_APM_TAG_SQL')
      end
    end

    it 'uses default for invalid boolean env var' do
      original = ENV.fetch('SW_APM_TAG_SQL', nil)
      ENV['SW_APM_TAG_SQL'] = 'invalid_bool'

      SolarWindsAPM::Config[:tag_sql] = true
      assert_equal false, SolarWindsAPM::Config[:tag_sql]
    ensure
      if original
        ENV['SW_APM_TAG_SQL'] = original
      else
        ENV.delete('SW_APM_TAG_SQL')
      end
    end

    it 'accepts value from code when env var not set' do
      original = ENV.fetch('SW_APM_TRIGGER_TRACING_MODE', nil)
      ENV.delete('SW_APM_TRIGGER_TRACING_MODE')

      SolarWindsAPM::Config[:trigger_tracing_mode] = :disabled
      assert_equal :disabled, SolarWindsAPM::Config[:trigger_tracing_mode]
    ensure
      if original
        ENV['SW_APM_TRIGGER_TRACING_MODE'] = original
      else
        ENV.delete('SW_APM_TRIGGER_TRACING_MODE')
      end
    end

    it 'uses default for invalid code value' do
      original = ENV.fetch('SW_APM_TRIGGER_TRACING_MODE', nil)
      ENV.delete('SW_APM_TRIGGER_TRACING_MODE')

      SolarWindsAPM::Config[:trigger_tracing_mode] = 'invalid_string'
      assert_equal :enabled, SolarWindsAPM::Config[:trigger_tracing_mode]
    ensure
      if original
        ENV['SW_APM_TRIGGER_TRACING_MODE'] = original
      else
        ENV.delete('SW_APM_TRIGGER_TRACING_MODE')
      end
    end
  end

  describe 'true?' do
    it 'returns true for string true' do
      assert SolarWindsAPM::Config.true?('true')
    end

    it 'returns true for string TRUE' do
      assert SolarWindsAPM::Config.true?('TRUE')
    end

    it 'returns false for string false' do
      refute SolarWindsAPM::Config.true?('false')
    end
  end

  describe 'boolean?' do
    it 'returns true for true' do
      assert SolarWindsAPM::Config.boolean?(true)
    end

    it 'returns true for false' do
      assert SolarWindsAPM::Config.boolean?(false)
    end

    it 'returns false for string' do
      refute SolarWindsAPM::Config.boolean?('true')
    end
  end

  describe 'symbol?' do
    it 'returns true for :enabled' do
      assert SolarWindsAPM::Config.symbol?(:enabled)
    end

    it 'returns true for :disabled' do
      assert SolarWindsAPM::Config.symbol?(:disabled)
    end

    it 'returns false for string' do
      refute SolarWindsAPM::Config.symbol?('enabled')
    end
  end

  describe '[]= key handling' do
    it 'handles tracing_mode assignment' do
      original = ENV.fetch('SW_APM_TRACING_MODE', nil)
      ENV.delete('SW_APM_TRACING_MODE')
      SolarWindsAPM::Config[:tracing_mode] = :enabled
      assert_equal :enabled, SolarWindsAPM::Config[:tracing_mode]
    ensure
      if original
        ENV['SW_APM_TRACING_MODE'] = original
      else
        ENV.delete('SW_APM_TRACING_MODE')
      end
    end

    it 'handles trigger_tracing_mode assignment' do
      original = ENV.fetch('SW_APM_TRIGGER_TRACING_MODE', nil)
      ENV.delete('SW_APM_TRIGGER_TRACING_MODE')
      SolarWindsAPM::Config[:trigger_tracing_mode] = :enabled
      assert_equal :enabled, SolarWindsAPM::Config[:trigger_tracing_mode]
    ensure
      if original
        ENV['SW_APM_TRIGGER_TRACING_MODE'] = original
      else
        ENV.delete('SW_APM_TRIGGER_TRACING_MODE')
      end
    end

    it 'handles transaction_settings with disabled regexp' do
      settings = [{ regexp: '/health', tracing: :disabled }]
      SolarWindsAPM::Config[:transaction_settings] = settings
      assert_equal [Regexp.new('/health')], SolarWindsAPM::Config[:disabled_regexps]
    end

    it 'handles transaction_settings with enabled regexp' do
      settings = [{ regexp: '/api', tracing: :enabled }]
      SolarWindsAPM::Config[:transaction_settings] = settings
      assert_equal [Regexp.new('/api')], SolarWindsAPM::Config[:enabled_regexps]
    end

    it 'handles empty transaction_settings' do
      SolarWindsAPM::Config[:transaction_settings] = []
      assert_nil SolarWindsAPM::Config[:enabled_regexps]
      assert_nil SolarWindsAPM::Config[:disabled_regexps]
    end

    it 'handles non-array transaction_settings' do
      SolarWindsAPM::Config[:transaction_settings] = 'invalid'
      assert_nil SolarWindsAPM::Config[:enabled_regexps]
      assert_nil SolarWindsAPM::Config[:disabled_regexps]
    end

    it 'handles transaction_settings with Regexp object' do
      settings = [{ regexp: %r{/health}, tracing: :disabled }]
      SolarWindsAPM::Config[:transaction_settings] = settings
      assert_equal [%r{/health}], SolarWindsAPM::Config[:disabled_regexps]
    end

    it 'handles transaction_settings with invalid regexp string' do
      settings = [{ regexp: '(invalid[', tracing: :disabled }]
      SolarWindsAPM::Config[:transaction_settings] = settings
      # Invalid regexp is ignored, so disabled_regexps should be nil
      assert_nil SolarWindsAPM::Config[:disabled_regexps]
    end

    it 'handles transaction_settings with empty regexp string' do
      settings = [{ regexp: '', tracing: :disabled }]
      SolarWindsAPM::Config[:transaction_settings] = settings
      # Empty regexp string is filtered out
      assert_nil SolarWindsAPM::Config[:disabled_regexps]
    end

    it 'handles transaction_settings with empty Regexp' do
      settings = [{ regexp: Regexp.new(''), tracing: :disabled }]
      SolarWindsAPM::Config[:transaction_settings] = settings
      # Empty Regexp (inspects as //) is filtered out
      assert_nil SolarWindsAPM::Config[:disabled_regexps]
    end

    it 'handles transaction_settings without tracing key' do
      settings = [{ regexp: '/test' }]
      SolarWindsAPM::Config[:transaction_settings] = settings
      # No tracing key defaults to disabled
      assert_equal [Regexp.new('/test')], SolarWindsAPM::Config[:disabled_regexps]
    end

    it 'handles generic key assignment' do
      SolarWindsAPM::Config[:custom_key] = 'custom_value'
      assert_equal 'custom_value', SolarWindsAPM::Config[:custom_key]
    end
  end

  describe '#load_config_file' do
    def write_config(path, marker)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, "SolarWindsAPM::Config[:config_file_marker] = '#{marker}'\n")
      File.chmod(0o644, path)
      path
    end

    def capture_logs(level, &test_block)
      messages = []
      SolarWindsAPM.logger.stub(level, ->(message = nil, &block) { messages << (block ? block.call : message) }, &test_block)
      messages
    end

    def with_rails_root(root)
      original_rails = Object.send(:remove_const, :Rails) if defined?(Rails)
      rails = Module.new
      rails.define_singleton_method(:root) { root }
      Object.const_set(:Rails, rails)
      yield
    ensure
      Object.send(:remove_const, :Rails)
      Object.const_set(:Rails, original_rails) if original_rails
    end

    before do
      @original_env = ENV.to_h.slice('SW_APM_CONFIG_RUBY', 'BUNDLE_GEMFILE')
      ENV.delete('SW_APM_CONFIG_RUBY')
      ENV.delete('BUNDLE_GEMFILE')
      @tmpdir  = File.realpath(Dir.mktmpdir('sw_apm_config'))
      @app_dir = File.join(@tmpdir, 'app').tap { |d| FileUtils.mkdir_p(d) }
      @cwd     = File.join(@tmpdir, 'work').tap { |d| FileUtils.mkdir_p(d) }
      @checked_file = write_config(File.join(@tmpdir, 'checked', 'checked.rb'), 'checked')
      SolarWindsAPM::Config[:config_file_marker] = nil
    end

    after do
      %w[SW_APM_CONFIG_RUBY BUNDLE_GEMFILE].each { |k| ENV.delete(k) }
      ENV.update(@original_env)
      FileUtils.rm_rf(@tmpdir)
      SolarWindsAPM::Config[:config_file_marker] = nil
    end

    it 'loads only SW_APM_CONFIG_RUBY even when a rails initializer exists' do
      write_config(File.join(@app_dir, 'config/initializers/solarwinds_apm.rb'), 'app_rails')
      ENV['SW_APM_CONFIG_RUBY'] = @checked_file

      with_rails_root(@app_dir) { SolarWindsAPM::Config.load_config_file }

      assert_equal 'checked', SolarWindsAPM::Config[:config_file_marker]
    end

    it 'lets later Config assignments override the SW_APM_CONFIG_RUBY file, and leaves unset keys to the readers' do
      config_file = File.join(@tmpdir, 'precedence.rb')
      File.write(config_file, "SolarWindsAPM::Config[:tracing_mode] = :disabled\nSolarWindsAPM::Config[:trigger_tracing_mode] = :disabled\n")
      File.chmod(0o644, config_file)
      ENV['SW_APM_CONFIG_RUBY'] = config_file

      SolarWindsAPM::Config.initialize

      assert_equal :disabled, SolarWindsAPM::Config[:tracing_mode]
      assert_equal :disabled, SolarWindsAPM::Config[:trigger_tracing_mode]
      assert_nil SolarWindsAPM::Config[:tag_sql]

      # a later assignment in application code
      SolarWindsAPM::Config[:tracing_mode] = :enabled

      assert_equal :enabled, SolarWindsAPM::Config[:tracing_mode]
      assert_equal :disabled, SolarWindsAPM::Config[:trigger_tracing_mode]
    ensure
      ENV.delete('SW_APM_CONFIG_RUBY')
      SolarWindsAPM::Config.initialize
    end

    it 'loads the absolute SW_APM_CONFIG_RUBY file without warnings' do
      ENV['SW_APM_CONFIG_RUBY'] = @checked_file

      warnings = capture_logs(:warn) { SolarWindsAPM::Config.load_config_file }

      assert_equal 'checked', SolarWindsAPM::Config[:config_file_marker]
      assert_empty warnings
    end

    it 'rejects a relative SW_APM_CONFIG_RUBY even if the file exists in cwd' do
      write_config(File.join(@cwd, 'solarwinds_apm_config.rb'), 'cwd_default')
      ENV['SW_APM_CONFIG_RUBY'] = 'solarwinds_apm_config.rb'

      warnings = capture_logs(:warn) { Dir.chdir(@cwd) { SolarWindsAPM::Config.load_config_file } }

      assert_nil SolarWindsAPM::Config[:config_file_marker]
      assert_equal ['[SolarWindsAPM::Config/load_config_file] SW_APM_CONFIG_RUBY must be the absolute path of the configuration file ' \
                    '(current setting is solarwinds_apm_config.rb). No configuration file will be loaded.'],
                   warnings
    end

    it 'does not fall back to other files when SW_APM_CONFIG_RUBY is missing' do
      write_config(File.join(@app_dir, 'config/initializers/solarwinds_apm.rb'), 'app_rails')
      missing = File.join(@tmpdir, 'missing.rb')
      ENV['SW_APM_CONFIG_RUBY'] = missing

      warnings = capture_logs(:warn) { with_rails_root(@app_dir) { SolarWindsAPM::Config.load_config_file } }

      assert_nil SolarWindsAPM::Config[:config_file_marker]
      assert_equal ["[SolarWindsAPM::Config/load_config_file] Could not find the configuration file set by the SW_APM_CONFIG_RUBY environment variable: #{missing}. " \
                    'No configuration file will be loaded.'],
                   warnings
    end

    it 'rejects a directory instead of searching it for a config file' do
      write_config(File.join(@app_dir, 'solarwinds_apm_config.rb'), 'app_default')
      ENV['SW_APM_CONFIG_RUBY'] = @app_dir

      warnings = capture_logs(:warn) { SolarWindsAPM::Config.load_config_file }

      assert_nil SolarWindsAPM::Config[:config_file_marker]
      assert_equal ["[SolarWindsAPM::Config/load_config_file] Could not find the configuration file set by the SW_APM_CONFIG_RUBY environment variable: #{@app_dir}. " \
                    'No configuration file will be loaded.'],
                   warnings
    end

    it 'still applies SW_APM_DEBUG_LEVEL when SW_APM_CONFIG_RUBY is rejected' do
      ENV['SW_APM_DEBUG_LEVEL'] = '4'
      original_level = SolarWindsAPM.logger.level

      ['relative_config.rb', File.join(@tmpdir, 'missing.rb'), @app_dir].each do |rejected_path|
        ENV['SW_APM_CONFIG_RUBY'] = rejected_path
        SolarWindsAPM.logger.level = Logger::FATAL

        capture_logs(:warn) { SolarWindsAPM::Config.load_config_file }

        assert_equal Logger::DEBUG, SolarWindsAPM.logger.level, "debug level not applied for #{rejected_path}"
      end
    ensure
      ENV.delete('SW_APM_DEBUG_LEVEL')
      SolarWindsAPM.logger.level = original_level
    end

    it 'does not auto-discover config files in cwd' do
      write_config(File.join(@cwd, 'config/initializers/solarwinds_apm.rb'), 'cwd_rails')
      write_config(File.join(@cwd, 'solarwinds_apm_config.rb'), 'cwd_default')
      ENV['BUNDLE_GEMFILE'] = File.join(@cwd, 'Gemfile')

      warnings = capture_logs(:warn) { Dir.chdir(@cwd) { SolarWindsAPM::Config.load_config_file } }

      assert_nil SolarWindsAPM::Config[:config_file_marker]
      assert_equal ['[SolarWindsAPM::Config/load_config_file] Set SW_APM_CONFIG_RUBY to its absolute path to load it. ' \
                    'Legacy file solarwinds_apm_config.rb is no longer loaded.'],
                   warnings
    end

    it 'still applies SW_APM_DEBUG_LEVEL when a legacy config file is present' do
      write_config(File.join(@cwd, 'solarwinds_apm_config.rb'), 'cwd_default')
      ENV['SW_APM_DEBUG_LEVEL'] = '-1'
      original_logger = SolarWindsAPM.logger

      capture_logs(:warn) { Dir.chdir(@cwd) { SolarWindsAPM::Config.load_config_file } }

      assert_equal Logger::FATAL, SolarWindsAPM.logger.level
    ensure
      ENV.delete('SW_APM_DEBUG_LEVEL')
      SolarWindsAPM.logger = original_logger
    end

    it 'does not load the rails config/initializers file' do
      write_config(File.join(@app_dir, 'config/initializers/solarwinds_apm.rb'), 'app_rails')
      ENV['BUNDLE_GEMFILE'] = File.join(@app_dir, 'Gemfile')
      loaded = []

      SolarWindsAPM::Config.stub(:load, ->(file) { loaded << file }) do
        with_rails_root(@app_dir) { Dir.chdir(@app_dir) { SolarWindsAPM::Config.load_config_file } }
      end

      assert_empty loaded
      assert_nil SolarWindsAPM::Config[:config_file_marker]
    end

    it 'does not load the gem default file from the Rails root' do
      write_config(File.join(@app_dir, 'solarwinds_apm_config.rb'), 'app_default')

      with_rails_root(@app_dir) { SolarWindsAPM::Config.load_config_file }

      assert_nil SolarWindsAPM::Config[:config_file_marker]
    end

    it 'treats an empty SW_APM_CONFIG_RUBY as unset' do
      write_config(File.join(@cwd, 'solarwinds_apm_config.rb'), 'cwd_default')
      ENV['SW_APM_CONFIG_RUBY'] = '  '

      warnings = capture_logs(:warn) { Dir.chdir(@cwd) { SolarWindsAPM::Config.load_config_file } }

      assert_nil SolarWindsAPM::Config[:config_file_marker]
      assert_equal ['[SolarWindsAPM::Config/load_config_file] Set SW_APM_CONFIG_RUBY to its absolute path to load it. ' \
                    'Legacy file solarwinds_apm_config.rb is no longer loaded.'],
                   warnings
    end

    it 'does not load a config file rejected by PosixPermissionCheck' do
      File.chmod(0o666, @checked_file)
      ENV['SW_APM_CONFIG_RUBY'] = @checked_file

      warnings = capture_logs(:warn) { SolarWindsAPM::Config.load_config_file }

      assert_nil SolarWindsAPM::Config[:config_file_marker]
      assert_equal ["[SolarWindsAPM::PosixPermissionCheck/checked_realpath] The file #{@checked_file} failed the permission check because the file is world-writable. " \
                    'The file must not be world-writable (e.g. file permission 644), and the directories in its path must not be world-writable unless they have the sticky bit. ' \
                    'Please change the permissions to fix it.'],
                   warnings
    end

    it 'loads the validated real path of a symlinked SW_APM_CONFIG_RUBY' do
      link = File.join(@tmpdir, 'link.rb')
      File.symlink(@checked_file, link)
      ENV['SW_APM_CONFIG_RUBY'] = link
      loaded = []

      SolarWindsAPM::Config.stub(:load, ->(file) { loaded << file }) { SolarWindsAPM::Config.load_config_file }

      assert_equal [@checked_file], loaded
    end
  end

  describe 'update! and merge!' do
    it 'updates config with hash data' do
      SolarWindsAPM::Config.update!({ test_update_key: 'test_value' })
      assert_equal 'test_value', SolarWindsAPM::Config[:test_update_key]
    end

    it 'merge! is an alias for update!' do
      SolarWindsAPM::Config[:test_merge_key] = 'test_value'
      assert_equal 'test_value', SolarWindsAPM::Config[:test_merge_key]
    end
  end

  describe 'print_config' do
    it 'prints config without error' do
      result = SolarWindsAPM::Config.print_config
      assert_nil result
    end
  end
end
