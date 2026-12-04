# frozen_string_literal: true

# Copyright (c) 2023 SolarWinds, LLC.
# All rights reserved.

require 'minitest_helper'
require 'tmpdir'
require 'fileutils'
require './lib/solarwinds_apm/config'

describe 'Config JSON Test' do
  let(:sampler_json) do
    <<~JSON
      {
        "file_format": "1.0-rc.2",
        "disabled": "${OTEL_SDK_DISABLED:-false}",
        "resource": {
          "detection/development": { "detectors": [{ "composer": null }, { "swo_k8s": { "namespace": "k8s-namespace" } }] }
        },
        "tracer_provider": {
          "sampler": {
            "swo_http": {
              "service_key": "token:my-service",
              "collector": "apm.collector.eu-01.cloud.solarwinds.com",
              "proxy": [{ "host": "<host>" }, { "port": "<port>" }],
              "tracing_enabled": false,
              "trigger_tracing_enabled": false,
              "transaction_settings": [
                { "tracing": "enabled", "regex": "/^.*$/" },
                { "tracing": "disabled", "regex": "/.*health.*/" },
                { "regex": "metrics" }
              ]
            }
          }
        }
      }
    JSON
  end

  before do
    @env_keys = %w[SW_APM_CONFIG_RUBY SW_APM_COLLECTOR SW_APM_TRIGGER_TRACING_MODE]
    @original_env = ENV.to_h.slice(*@env_keys)
    @env_keys.each { |k| ENV.delete(k) }
    @config_keys = %i[service_key tracing_mode trigger_tracing_mode transaction_settings]
    @original_config = @config_keys.to_h { |k| [k, SolarWindsAPM::Config[k]] }
    SolarWindsAPM::Config[:service_key] = nil
    @tmpdir = File.realpath(Dir.mktmpdir('sw_apm_config'))
  end

  after do
    @env_keys.each { |k| ENV.delete(k) }
    @original_config.each { |k, v| SolarWindsAPM::Config[k] = v }
    ENV.update(@original_env)
    FileUtils.rm_rf(@tmpdir)
  end

  def capture_logs(level, &test_block)
    messages = []
    SolarWindsAPM.logger.stub(level, ->(message = nil, &block) { messages << (block ? block.call : message) }, &test_block)
    messages
  end

  def load_content(content, filename: 'config.json')
    path = File.join(@tmpdir, filename)
    File.write(path, content)
    File.chmod(0o644, path)
    ENV['SW_APM_CONFIG_RUBY'] = path
    capture_logs(:warn) { SolarWindsAPM::Config.load_config_file }
  end

  it 'maps the swo_http sampler settings' do
    assert_empty load_content(sampler_json)

    assert_equal 'token:my-service', SolarWindsAPM::Config[:service_key]
    assert_equal :disabled, SolarWindsAPM::Config[:tracing_mode]
    assert_equal :disabled, SolarWindsAPM::Config[:trigger_tracing_mode]
    assert_equal [{ tracing: :enabled, regexp: '^.*$' },
                  { tracing: :disabled, regexp: '.*health.*' },
                  { tracing: :disabled, regexp: 'metrics' }],
                 SolarWindsAPM::Config[:transaction_settings]
    assert_equal [/^.*$/], SolarWindsAPM::Config[:enabled_regexps]
    assert_equal [/.*health.*/, /metrics/], SolarWindsAPM::Config[:disabled_regexps]
    assert_equal 'apm.collector.eu-01.cloud.solarwinds.com', ENV.fetch('SW_APM_COLLECTOR', nil)
  end

  it 'preserves escaped characters in a regex' do
    assert_empty load_content('{"tracer_provider":{"sampler":{"swo_http":{"transaction_settings":[{"regex":"\/\\\\.(css|js)$\/"}]}}}}')

    assert_equal [/\.(css|js)$/], SolarWindsAPM::Config[:disabled_regexps]
  end

  it 'warns when no supported settings are found' do
    warnings = load_content('{"tracer_provider": {}}')

    assert_nil SolarWindsAPM::Config[:service_key]
    assert_equal 1, warnings.size
    assert_includes warnings.first, 'No supported settings found'
  end

  it 'does not log the content of an invalid file' do
    warnings = load_content('{"service_key": secret-token:name}')

    assert_nil SolarWindsAPM::Config[:service_key]
    assert_equal 1, warnings.size
    assert_includes warnings.first, 'JSON::ParserError'
    refute_includes warnings.first, 'secret'
  end

  it 'recognizes the file extension case-insensitively' do
    # Valid YAML but invalid JSON, so the error shows that the file is read as JSON
    warnings = load_content('{"service_key": name}', filename: 'config.JSON')

    assert_equal 1, warnings.size
    assert_includes warnings.first, 'JSON::ParserError'
  end
end
