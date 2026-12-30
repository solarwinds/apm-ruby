# frozen_string_literal: true

# Copyright (c) 2025 SolarWinds, LLC.
# All rights reserved.

require 'minitest_helper'
require './lib/solarwinds_apm/config'
require './lib/solarwinds_apm/otel_config'

describe 'OTelConfig response propagator resolution, initialization validation, and config accessor' do
  describe 'resolve_response_propagator' do
    it 'creates new rack setting when none exists' do
      config_map = nil
      config_map = SolarWindsAPM::OTelConfig.class_variable_get(:@@config_map)
      original = config_map['OpenTelemetry::Instrumentation::Rack']
      config_map.delete('OpenTelemetry::Instrumentation::Rack')

      SolarWindsAPM::OTelConfig.resolve_response_propagator

      rack_setting = config_map['OpenTelemetry::Instrumentation::Rack']
      refute_nil rack_setting
      assert rack_setting[:response_propagators].is_a?(Array)
      assert_equal 1, rack_setting[:response_propagators].length
    ensure
      if config_map && original
        config_map['OpenTelemetry::Instrumentation::Rack'] = original
      elsif config_map
        config_map.delete('OpenTelemetry::Instrumentation::Rack')
      end
    end

    it 'appends to existing array of response_propagators' do
      config_map = nil
      config_map = SolarWindsAPM::OTelConfig.class_variable_get(:@@config_map)
      original = config_map['OpenTelemetry::Instrumentation::Rack']

      existing_propagator = Object.new
      config_map['OpenTelemetry::Instrumentation::Rack'] = { response_propagators: [existing_propagator] }

      SolarWindsAPM::OTelConfig.resolve_response_propagator

      rack_setting = config_map['OpenTelemetry::Instrumentation::Rack']
      assert_equal 2, rack_setting[:response_propagators].length
      assert_equal existing_propagator, rack_setting[:response_propagators][0]
    ensure
      if config_map && original
        config_map['OpenTelemetry::Instrumentation::Rack'] = original
      elsif config_map
        config_map.delete('OpenTelemetry::Instrumentation::Rack')
      end
    end

    it 'sets response_propagators when nil in existing rack setting' do
      config_map = nil
      config_map = SolarWindsAPM::OTelConfig.class_variable_get(:@@config_map)
      original = config_map['OpenTelemetry::Instrumentation::Rack']

      config_map['OpenTelemetry::Instrumentation::Rack'] = { response_propagators: nil }

      SolarWindsAPM::OTelConfig.resolve_response_propagator

      rack_setting = config_map['OpenTelemetry::Instrumentation::Rack']
      assert rack_setting[:response_propagators].is_a?(Array)
      assert_equal 1, rack_setting[:response_propagators].length
    ensure
      if config_map && original
        config_map['OpenTelemetry::Instrumentation::Rack'] = original
      elsif config_map
        config_map.delete('OpenTelemetry::Instrumentation::Rack')
      end
    end

    it 'warns when response_propagators is not an Array' do
      config_map = nil
      config_map = SolarWindsAPM::OTelConfig.class_variable_get(:@@config_map)
      original = config_map['OpenTelemetry::Instrumentation::Rack']

      config_map['OpenTelemetry::Instrumentation::Rack'] = { response_propagators: 'not_an_array' }

      SolarWindsAPM::OTelConfig.resolve_response_propagator

      # Should keep original invalid type
      rack_setting = config_map['OpenTelemetry::Instrumentation::Rack']
      assert_equal 'not_an_array', rack_setting[:response_propagators]
    ensure
      if config_map && original
        config_map['OpenTelemetry::Instrumentation::Rack'] = original
      elsif config_map
        config_map.delete('OpenTelemetry::Instrumentation::Rack')
      end
    end
  end

  describe 'initialize_with_config' do
    it 'warns and returns when no block given' do
      result = SolarWindsAPM::OTelConfig.initialize_with_config
      assert_nil result
    end

    it 'warns and returns for empty config_map' do
      nil
      original_map = nil
      config_map = SolarWindsAPM::OTelConfig.class_variable_get(:@@config_map)
      original_map = config_map.dup

      config_map.clear

      result = SolarWindsAPM::OTelConfig.initialize_with_config do |_config|
        # intentionally provide nothing
      end

      assert_nil result
    ensure
      SolarWindsAPM::OTelConfig.class_variable_set(:@@config_map, original_map) if original_map
    end
  end

  describe '[] accessor' do
    it 'returns value for given key' do
      config = nil
      config = SolarWindsAPM::OTelConfig.class_variable_get(:@@config)
      config[:test_key_otel] = 'test_value'
      assert_equal 'test_value', SolarWindsAPM::OTelConfig[:test_key_otel]
    ensure
      config&.delete(:test_key_otel)
    end

    it 'returns nil for missing key' do
      assert_nil SolarWindsAPM::OTelConfig[:nonexistent_key_xyz]
    end
  end

  describe 'agent_enabled' do
    it 'returns boolean' do
      result = SolarWindsAPM::OTelConfig.agent_enabled
      assert [true, false].include?(result)
    end
  end

  describe 'service name logging' do
    before do
      @original_logger = SolarWindsAPM.logger
      @log_io = StringIO.new
      SolarWindsAPM.logger = Logger.new(@log_io, level: Logger::INFO)
      @original_key = ENV.delete('SW_APM_SERVICE_KEY')
    end

    after do
      SolarWindsAPM.logger = @original_logger
      @original_key ? ENV['SW_APM_SERVICE_KEY'] = @original_key : ENV.delete('SW_APM_SERVICE_KEY')
    end

    it 'warns when the service key carries a service name' do
      ENV['SW_APM_SERVICE_KEY'] = 'api-token:my-service'
      SolarWindsAPM::OTelConfig.warn_service_key_service_name_deprecated

      assert_includes @log_io.string, 'WARN'
      assert_includes @log_io.string, 'service name component of SW_APM_SERVICE_KEY is deprecated'
    end

    it 'does not warn for a token-only service key' do
      ENV['SW_APM_SERVICE_KEY'] = 'api-token'
      SolarWindsAPM::OTelConfig.warn_service_key_service_name_deprecated
      ENV['SW_APM_SERVICE_KEY'] = 'api-token:'
      SolarWindsAPM::OTelConfig.warn_service_key_service_name_deprecated

      refute_includes @log_io.string, 'deprecated'
    end

    it 'logs the resolved service name at info level' do
      resource = OpenTelemetry::SDK::Resources::Resource.create('service.name' => 'resolved-svc')
      SolarWindsAPM::OTelConfig.log_resolved_service_name(resource)

      assert_includes @log_io.string, 'INFO'
      assert_includes @log_io.string, 'Resolved service name: resolved-svc'
    end

    it 'logs the service name of the default resource when the given resource has none' do
      default_resource = OpenTelemetry::SDK::Resources::Resource.create('service.name' => 'lambda-svc')
      resource = OpenTelemetry::SDK::Resources::Resource.create({})
      OpenTelemetry::SDK::Resources::Resource.stub(:default, default_resource) do
        SolarWindsAPM::OTelConfig.log_resolved_service_name(resource)
      end

      # assert_includes used because the log line has a timestamp and pid
      assert_includes @log_io.string, 'Resolved service name: lambda-svc'
    end
  end

  describe 'service name resolved during initialization' do
    before do
      @original_env = ENV.to_hash
      @original_logger = SolarWindsAPM.logger
      @original_state = %i[@@config @@config_map @@agent_enabled].to_h { |var| [var, SolarWindsAPM::OTelConfig.class_variable_get(var)] }
      @log_io = StringIO.new
      SolarWindsAPM.logger = Logger.new(@log_io, level: Logger::INFO)
      SolarWindsAPM::OTelConfig.class_variable_set(:@@config, {})
      SolarWindsAPM::OTelConfig.class_variable_set(:@@config_map, {})
      SolarWindsAPM::OTelConfig.class_variable_set(:@@agent_enabled, false)

      %w[OTEL_SERVICE_NAME OTEL_RESOURCE_ATTRIBUTES OTEL_LOG_LEVEL].each { |key| ENV.delete(key) }
      %w[TRACES METRICS LOGS].each { |signal| ENV["OTEL_#{signal}_EXPORTER"] = 'none' }
      ENV['SW_APM_SERVICE_KEY'] = 'this-is-a-dummy-api-token-for-testing-111111111111111111111111111111111'
    end

    after do
      ENV.replace(@original_env)
      SolarWindsAPM.logger = @original_logger
      @original_state.each { |var, value| SolarWindsAPM::OTelConfig.class_variable_set(var, value) }
    end

    # runs initialization with the http sampler stubbed, so no settings are requested; returns the sampler config
    def initialize_otel_config(&block)
      sampler_config = nil
      stub_sampler = lambda do |config|
        sampler_config = config
        OpenTelemetry::SDK::Trace::Samplers::ALWAYS_ON
      end

      empty_resource = OpenTelemetry::SDK::Resources::Resource.create({})
      SolarWindsAPM::ResourceDetector.stub(:detect, empty_resource) do
        SolarWindsAPM::HttpSampler.stub(:new, stub_sampler) do
          block ? SolarWindsAPM::OTelConfig.initialize_with_config(&block) : SolarWindsAPM::OTelConfig.initialize
        end
      end
      sampler_config
    end

    def provider_service_name
      OpenTelemetry.tracer_provider.resource.attribute_enumerator.to_h['service.name']
    end

    it 'uses the in-code RESOURCE_ATTRIBUTES service name for a token-only key' do
      sampler_config = initialize_otel_config do |config|
        config['RESOURCE_ATTRIBUTES'] = { 'service.name' => 'in-code-service' }
      end

      _(SolarWindsAPM::OTelConfig.agent_enabled).must_equal true
      _(provider_service_name).must_equal 'in-code-service'
      _(sampler_config[:service]).must_equal 'in-code-service'
      _(ENV.fetch('OTEL_SERVICE_NAME', nil)).must_equal 'in-code-service'
      assert_includes @log_io.string, 'Resolved service name: in-code-service'
      refute_includes @log_io.string, 'No service name configured'
    end

    it 'preserves OTEL_SERVICE_NAME for export and log correlation while normalizing sampling' do
      ENV['OTEL_SERVICE_NAME'] = 'Payments'
      sampler_config = initialize_otel_config

      _(provider_service_name).must_equal 'Payments'
      _(sampler_config[:service]).must_equal 'payments'
      _(ENV.fetch('OTEL_SERVICE_NAME', nil)).must_equal 'Payments'
      correlation = SolarWindsAPM::Config.stub(:[], :always) { SolarWindsAPM::API::CurrentTraceInfo::TraceInfo.new.hash_for_log }
      assert_equal 'Payments', correlation['resource.service.name']
      assert_includes @log_io.string, 'Resolved service name: Payments'
    end

    it 'preserves in-code resource names for export and log correlation while normalizing sampling' do
      ENV['OTEL_SERVICE_NAME'] = 'Other Service'
      sampler_config = initialize_otel_config do |config|
        config['RESOURCE_ATTRIBUTES'] = { 'service.name' => 'In-Code Service' }
      end

      assert_equal 'In-Code Service', provider_service_name
      assert_equal 'in-codeservice', sampler_config[:service]
      assert_equal 'In-Code Service', ENV.fetch('OTEL_SERVICE_NAME')
      correlation = SolarWindsAPM::Config.stub(:[], :always) { SolarWindsAPM::API::CurrentTraceInfo::TraceInfo.new.hash_for_log }
      assert_equal 'In-Code Service', correlation['resource.service.name']
      assert_includes @log_io.string, 'Resolved service name: In-Code Service'
    end

    it 'preserves service names in Resource objects' do
      sampler_config = initialize_otel_config do |config|
        config['RESOURCE_ATTRIBUTES'] = OpenTelemetry::SDK::Resources::Resource.create('service.name' => 'Resource Service')
      end

      assert_equal 'Resource Service', provider_service_name
      assert_equal 'resourceservice', sampler_config[:service]
      assert_equal 'Resource Service', ENV.fetch('OTEL_SERVICE_NAME')
    end

    it 'preserves OTEL_RESOURCE_ATTRIBUTES service names for export and log correlation' do
      ENV['OTEL_RESOURCE_ATTRIBUTES'] = 'service.name=Billing-Service'
      sampler_config = initialize_otel_config

      assert_equal 'Billing-Service', provider_service_name
      assert_equal 'billing-service', sampler_config[:service]
      assert_equal 'Billing-Service', ENV.fetch('OTEL_SERVICE_NAME')
      assert_includes @log_io.string, 'Resolved service name: Billing-Service'
    end

    it 'preserves explicit names even when they normalize to an empty sampler name' do
      ENV['OTEL_SERVICE_NAME'] = '###'
      sampler_config = initialize_otel_config

      assert_equal '###', provider_service_name
      assert_equal 'unknown_service', sampler_config[:service]
      assert_equal '###', ENV.fetch('OTEL_SERVICE_NAME')
      assert_includes @log_io.string, 'Resolved service name: ###'
      refute_includes @log_io.string, 'No service name configured'
    end

    it 'does not insert service name delimiters into resource attributes' do
      ENV['OTEL_SERVICE_NAME'] = 'Payments,custom.attribute=Injected'
      sampler_config = initialize_otel_config

      assert_equal 'Payments,custom.attribute=Injected', provider_service_name
      assert_equal 'paymentscustom.attributeinjected', sampler_config[:service]
      refute_match(/custom\.attribute=Injected/, ENV.fetch('OTEL_RESOURCE_ATTRIBUTES'))
    end

    it 'warns and uses the legacy service key suffix when no other name is set' do
      ENV['SW_APM_SERVICE_KEY'] = "#{ENV.fetch('SW_APM_SERVICE_KEY')}:legacy-service"
      warnings = []
      capture_warning = ->(message = nil, &block) { warnings << (block ? block.call : message) }
      sampler_config = SolarWindsAPM.logger.stub(:warn, capture_warning) { initialize_otel_config }

      expected_warning = '[SolarWindsAPM::OTelConfig/warn_service_key_service_name_deprecated] ' \
                         'The service name component of SW_APM_SERVICE_KEY is deprecated and will be removed in a future release. ' \
                         'Set the service name with OTEL_SERVICE_NAME or service.name in OTEL_RESOURCE_ATTRIBUTES instead.'
      assert_equal [expected_warning], warnings.grep(%r{\A\[SolarWindsAPM::OTelConfig/warn_service_key_service_name_deprecated\]})
      assert_equal 'legacy-service', provider_service_name
      assert_equal 'legacy-service', sampler_config.fetch(:service)
    end

    it 'falls back to unknown_service everywhere when OTEL_SERVICE_NAME is empty' do
      ENV['OTEL_SERVICE_NAME'] = ''
      sampler_config = initialize_otel_config

      _(provider_service_name).must_equal 'unknown_service'
      _(sampler_config[:service]).must_equal 'unknown_service'
      _(ENV.fetch('OTEL_SERVICE_NAME', nil)).must_equal 'unknown_service'
      assert_includes @log_io.string, 'No service name configured. Using unknown_service.'
      assert_includes @log_io.string, 'Resolved service name: unknown_service'
    end

    # initializes with the tracer provider OpenTelemetry has before the SDK is configured
    def assert_agent_disabled_without_sdk
      ENV['OTEL_SERVICE_NAME'] = 'my-service'
      sampler_config = OpenTelemetry.stub(:tracer_provider, OpenTelemetry::Internal::ProxyTracerProvider.new) { initialize_otel_config }

      assert_nil sampler_config
      assert_nil SolarWindsAPM::OTelConfig[:metrics_processor]
      refute SolarWindsAPM::OTelConfig.agent_enabled
      # assert_includes used because the log lines have a timestamp and pid
      assert_includes @log_io.string, 'INFO -- : [SolarWindsAPM::OTelConfig/log_resolved_service_name] Resolved service name: my-service'
      assert_includes @log_io.string, 'WARN -- : [SolarWindsAPM::OTelConfig/initialize] OpenTelemetry SDK is disabled by OTEL_SDK_DISABLED ' \
                                      'or failed to configure (see previous log messages). Agent disabled.'
    end

    it 'logs the service name and disables the agent when the SDK is disabled' do
      ENV['OTEL_SDK_DISABLED'] = 'true'
      assert_agent_disabled_without_sdk
    end

    it 'logs the service name and disables the agent when the SDK configuration fails' do
      OpenTelemetry::SDK::Configurator.stub(:new, -> { raise 'configuration failure' }) do
        assert_agent_disabled_without_sdk
      end
    end

    it 'does not enable the agent for a whitespace-only service key' do
      ENV['SW_APM_SERVICE_KEY'] = '   '
      sampler_config = initialize_otel_config

      assert_nil sampler_config
      _(SolarWindsAPM::OTelConfig.agent_enabled).must_equal false
    end
  end

  describe 'default values applied where settings are read' do
    before do
      @original_env = %w[SW_APM_TAG_SQL SW_APM_TRIGGER_TRACING_MODE].to_h { |key| [key, ENV.delete(key)] }
      SolarWindsAPM::Config.initialize
    end

    after do
      @original_env.each { |key, value| value ? ENV[key] = value : ENV.delete(key) }
      SolarWindsAPM::Config.initialize
    end

    it 'defaults tag_sql to false and trigger_tracing_mode to :enabled' do
      refute SolarWindsAPM::OTelConfig.tag_sql_enabled?
      assert_equal :enabled, SolarWindsAPM::OTelConfig.trigger_tracing_mode
    end

    it 'uses the Config value when the env var is unset' do
      set_sw_config(:tag_sql, true)
      set_sw_config(:trigger_tracing_mode, :disabled)

      assert SolarWindsAPM::OTelConfig.tag_sql_enabled?
      assert_equal :disabled, SolarWindsAPM::OTelConfig.trigger_tracing_mode
    end

    it 'applies SW_APM_TAG_SQL and SW_APM_TRIGGER_TRACING_MODE even when the Config key is not set' do
      ENV['SW_APM_TAG_SQL'] = 'TRUE'
      ENV['SW_APM_TRIGGER_TRACING_MODE'] = 'Disabled'

      assert SolarWindsAPM::OTelConfig.tag_sql_enabled?
      assert_equal :disabled, SolarWindsAPM::OTelConfig.trigger_tracing_mode
    end

    it 'lets the env var win over a Config value, and the Config value win over the default' do
      set_sw_config(:tag_sql, true)
      set_sw_config(:trigger_tracing_mode, :disabled)
      assert SolarWindsAPM::OTelConfig.tag_sql_enabled?
      assert_equal :disabled, SolarWindsAPM::OTelConfig.trigger_tracing_mode

      ENV['SW_APM_TAG_SQL'] = 'false'
      ENV['SW_APM_TRIGGER_TRACING_MODE'] = 'enabled'
      refute SolarWindsAPM::OTelConfig.tag_sql_enabled?
      assert_equal :enabled, SolarWindsAPM::OTelConfig.trigger_tracing_mode
    end

    it 'ignores invalid env values' do
      ENV['SW_APM_TAG_SQL'] = 'yes'
      ENV['SW_APM_TRIGGER_TRACING_MODE'] = 'maybe'

      refute SolarWindsAPM::OTelConfig.tag_sql_enabled?
      assert_equal :enabled, SolarWindsAPM::OTelConfig.trigger_tracing_mode
    end
  end
end
