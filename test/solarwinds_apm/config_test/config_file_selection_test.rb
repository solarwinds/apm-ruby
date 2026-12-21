# frozen_string_literal: true

# Copyright (c) 2023 SolarWinds, LLC.
# All rights reserved.

require 'minitest_helper'
require 'tmpdir'
require 'fileutils'
require './lib/solarwinds_apm/config'

describe 'Config File Selection Test' do
  describe '#load_config_file' do
    def write_config(path, marker)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, "SolarWindsAPM::Config[:config_file_marker] = '#{marker}'\n")
      File.chmod(0o644, path)
      path
    end

    def write_yaml_config(path, service_key)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, { 'tracer_provider' => { 'sampler' => { 'swo_http' => { 'service_key' => service_key } } } }.to_yaml)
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
      @env_keys = %w[SW_APM_CONFIG_RUBY BUNDLE_GEMFILE]
      @original_env = ENV.to_h.slice(*@env_keys)
      @env_keys.each { |k| ENV.delete(k) }
      @original_service_key = SolarWindsAPM::Config[:service_key]
      SolarWindsAPM::Config[:service_key] = nil
      @tmpdir  = File.realpath(Dir.mktmpdir('sw_apm_config'))
      @app_dir = File.join(@tmpdir, 'app').tap { |d| FileUtils.mkdir_p(d) }
      @cwd     = File.join(@tmpdir, 'work').tap { |d| FileUtils.mkdir_p(d) }
      @checked_file = write_yaml_config(File.join(@tmpdir, 'checked', 'checked.yaml'), 'token:checked')
      SolarWindsAPM::Config[:config_file_marker] = nil
    end

    after do
      @env_keys.each { |k| ENV.delete(k) }
      SolarWindsAPM::Config[:service_key] = @original_service_key
      ENV.update(@original_env)
      FileUtils.rm_rf(@tmpdir)
      SolarWindsAPM::Config[:config_file_marker] = nil
    end

    it 'loads only SW_APM_CONFIG_RUBY even when a rails initializer exists' do
      write_config(File.join(@app_dir, 'config/initializers/solarwinds_apm.rb'), 'app_rails')
      ENV['SW_APM_CONFIG_RUBY'] = @checked_file

      with_rails_root(@app_dir) { SolarWindsAPM::Config.load_config_file }

      assert_equal 'token:checked', SolarWindsAPM::Config[:service_key]
      assert_nil SolarWindsAPM::Config[:config_file_marker]
    end

    it 'loads the absolute SW_APM_CONFIG_RUBY file without warnings' do
      ENV['SW_APM_CONFIG_RUBY'] = @checked_file

      warnings = capture_logs(:warn) { SolarWindsAPM::Config.load_config_file }

      assert_equal 'token:checked', SolarWindsAPM::Config[:service_key]
      assert_empty warnings
    end

    it 'rejects a relative SW_APM_CONFIG_RUBY even if the file exists in cwd' do
      write_yaml_config(File.join(@cwd, 'config.yaml'), 'token:cwd')
      ENV['SW_APM_CONFIG_RUBY'] = 'config.yaml'

      warnings = capture_logs(:warn) { Dir.chdir(@cwd) { SolarWindsAPM::Config.load_config_file } }

      assert_nil SolarWindsAPM::Config[:service_key]
      assert_equal ['[SolarWindsAPM::Config/config_file_from_env] SW_APM_CONFIG_RUBY must be the absolute path of the configuration file ' \
                    '(current setting is config.yaml). No configuration file will be loaded.'],
                   warnings
    end

    it 'does not fall back to other files when SW_APM_CONFIG_RUBY is missing' do
      write_config(File.join(@app_dir, 'config/initializers/solarwinds_apm.rb'), 'app_rails')
      missing = File.join(@tmpdir, 'missing.yaml')
      ENV['SW_APM_CONFIG_RUBY'] = missing

      warnings = capture_logs(:warn) { with_rails_root(@app_dir) { SolarWindsAPM::Config.load_config_file } }

      assert_nil SolarWindsAPM::Config[:config_file_marker]
      assert_equal ["[SolarWindsAPM::Config/config_file_from_env] Could not find the configuration file set by the SW_APM_CONFIG_RUBY environment variable: #{missing}. " \
                    'No configuration file will be loaded.'],
                   warnings
    end

    it 'rejects a directory instead of searching it for a config file' do
      write_yaml_config(File.join(@app_dir, 'config.yaml'), 'token:app')
      ENV['SW_APM_CONFIG_RUBY'] = @app_dir

      warnings = capture_logs(:warn) { SolarWindsAPM::Config.load_config_file }

      assert_nil SolarWindsAPM::Config[:service_key]
      assert_equal ["[SolarWindsAPM::Config/config_file_from_env] Could not find the configuration file set by the SW_APM_CONFIG_RUBY environment variable: #{@app_dir}. " \
                    'No configuration file will be loaded.'],
                   warnings
    end

    it 'still applies OTEL_LOG_LEVEL when SW_APM_CONFIG_RUBY is rejected' do
      original_env = ENV.fetch('OTEL_LOG_LEVEL', nil)
      ENV['OTEL_LOG_LEVEL'] = 'debug'
      original_level = SolarWindsAPM.logger.level

      ['relative_config.yaml', File.join(@tmpdir, 'missing.yaml'), @app_dir].each do |rejected_path|
        ENV['SW_APM_CONFIG_RUBY'] = rejected_path
        SolarWindsAPM.logger.level = Logger::FATAL

        capture_logs(:warn) { SolarWindsAPM::Config.load_config_file }

        assert_equal Logger::DEBUG, SolarWindsAPM.logger.level, "debug level not applied for #{rejected_path}"
      end
    ensure
      ENV['OTEL_LOG_LEVEL'] = original_env
      SolarWindsAPM.logger.level = original_level
    end

    it 'does not auto-discover config files in cwd' do
      write_config(File.join(@cwd, 'config/initializers/solarwinds_apm.rb'), 'cwd_rails')
      write_config(File.join(@cwd, 'solarwinds_apm_config.rb'), 'cwd_default')
      ENV['BUNDLE_GEMFILE'] = File.join(@cwd, 'Gemfile')

      warnings = capture_logs(:warn) { Dir.chdir(@cwd) { SolarWindsAPM::Config.load_config_file } }

      assert_nil SolarWindsAPM::Config[:config_file_marker]
      assert_equal ['[SolarWindsAPM::Config/load_config_file] Set SW_APM_CONFIG_RUBY to the absolute path of a YAML file to load it. ' \
                    'Legacy file solarwinds_apm_config.rb is no longer loaded.'],
                   warnings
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
      assert_equal ['[SolarWindsAPM::Config/load_config_file] Set SW_APM_CONFIG_RUBY to the absolute path of a YAML file to load it. ' \
                    'Legacy file solarwinds_apm_config.rb is no longer loaded.'],
                   warnings
    end

    it 'does not load a config file rejected by PosixPermissionCheck' do
      File.chmod(0o666, @checked_file)
      ENV['SW_APM_CONFIG_RUBY'] = @checked_file

      warnings = capture_logs(:warn) { SolarWindsAPM::Config.load_config_file }

      assert_nil SolarWindsAPM::Config[:service_key]
      assert_equal ["[SolarWindsAPM::PosixPermissionCheck/checked_realpath] The file #{@checked_file} failed the permission check because the file is world-writable. " \
                    'The file must not be world-writable (e.g. file permission 644), and the directories in its path must not be world-writable unless they have the sticky bit. ' \
                    'Please change the permissions to fix it.'],
                   warnings
    end

    it 'loads the validated real path of a symlinked SW_APM_CONFIG_RUBY' do
      link = File.join(@tmpdir, 'link.yaml')
      File.symlink(@checked_file, link)
      ENV['SW_APM_CONFIG_RUBY'] = link
      loaded = []

      SolarWindsAPM::Config.stub(:load_yaml_config, ->(file) { loaded << file }) { SolarWindsAPM::Config.load_config_file }

      assert_equal [@checked_file], loaded
    end
  end
end
