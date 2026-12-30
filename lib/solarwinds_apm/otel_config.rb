# frozen_string_literal: true

# © 2023 SolarWinds Worldwide, LLC. All rights reserved.
#
# Licensed under the Apache License, Version 2.0 (the "License"); you may not use this file except in compliance with the License. You may obtain a copy of the License at:http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software distributed under the License is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied. See the License for the specific language governing permissions and limitations under the License.

require_relative 'api'
require_relative 'support'
require_relative 'opentelemetry'
require_relative 'sampling'

module SolarWindsAPM
  # OTelConfig module
  module OTelConfig
    @@config           = {}
    @@config_map       = {}
    @@agent_enabled    = false

    RESOURCE_ATTRIBUTES = 'RESOURCE_ATTRIBUTES'

    def self.initialize
      return unless defined?(::OpenTelemetry::SDK::Configurator)

      SolarWindsAPM::Config.set_log_level
      is_lambda = SolarWindsAPM::Utils.determine_lambda

      # add response propagator to rack instrumentation
      resolve_response_propagator

      # dbo: traceparent injection as sql comments
      require_relative 'patch/tag_sql_patch' if tag_sql_enabled?

      # endpoint and service_key for non-lambda
      otlp_endpoint = nil
      unless is_lambda
        warn_service_key_service_name_deprecated
        otlp_endpoint = SolarWindsAPM::OTLPEndPoint.new
        otlp_endpoint.config_otlp_token_and_endpoint(configured_service_name: configured_resource_service_name)
        return if otlp_endpoint.token.nil?
      end

      service_name_attribute = is_lambda ? "service.name=#{ENV.fetch('OTEL_SERVICE_NAME', nil)}," : ''
      ENV['OTEL_RESOURCE_ATTRIBUTES'] = "sw.apm.version=#{SolarWindsAPM::Version::STRING},sw.data.module=apm,#{service_name_attribute}" + ENV['OTEL_RESOURCE_ATTRIBUTES'].to_s

      # resource attributes
      mandatory_resource = SolarWindsAPM::ResourceDetector.detect
      additional_attributes = @@config_map[RESOURCE_ATTRIBUTES]
      if additional_attributes
        final_attributes = if additional_attributes.instance_of?(::OpenTelemetry::SDK::Resources::Resource)
                             mandatory_resource.merge(additional_attributes)
                           elsif additional_attributes.instance_of?(Hash)
                             mandatory_resource.merge(::OpenTelemetry::SDK::Resources::Resource.create(additional_attributes))
                           else
                             mandatory_resource.merge({})
                           end
        @@config_map.delete(RESOURCE_ATTRIBUTES)
      else
        final_attributes = mandatory_resource.merge({})
      end

      final_attributes = final_attributes.merge(::OpenTelemetry::SDK::Resources::Resource.create('service.name' => ENV.fetch('OTEL_SERVICE_NAME'))) unless otlp_endpoint.nil?

      # set gzip compression
      %w[TRACES METRICS LOGS].each do |signal|
        ENV["OTEL_EXPORTER_OTLP_#{signal}_COMPRESSION"] = 'gzip' if ENV["OTEL_EXPORTER_OTLP_#{signal}_COMPRESSION"].to_s.empty? && ENV['OTEL_EXPORTER_OTLP_COMPRESSION'].to_s.empty?
      end

      # set http stable semconv
      ENV['OTEL_SEMCONV_STABILITY_OPT_IN'] = 'http' if ENV['OTEL_SEMCONV_STABILITY_OPT_IN'].to_s.empty?

      # set delta temporality
      ENV['OTEL_EXPORTER_OTLP_METRICS_TEMPORALITY_PREFERENCE'] = 'delta' if ENV['OTEL_EXPORTER_OTLP_METRICS_TEMPORALITY_PREFERENCE'].to_s.empty?

      # disable log bridge by default
      ENV['OTEL_RUBY_INSTRUMENTATION_LOGGER_ENABLED'] = 'false' unless %w[true false].include?(ENV['OTEL_RUBY_INSTRUMENTATION_LOGGER_ENABLED'].to_s)

      log_resolved_service_name(final_attributes)

      ::OpenTelemetry::SDK.configure do |c|
        c.resource = final_attributes
        c.use_all(@@config_map)
      end

      unless ::OpenTelemetry.tracer_provider.is_a?(::OpenTelemetry::SDK::Trace::TracerProvider)
        SolarWindsAPM.logger.warn do
          "[#{name}/#{__method__}] OpenTelemetry SDK is disabled by OTEL_SDK_DISABLED or failed to configure (see previous log messages). Agent disabled."
        end
        return # early exist if SDK.configure fail
      end

      # append our propagators
      ::OpenTelemetry.propagation.instance_variable_get(:@propagators).append(SolarWindsAPM::OpenTelemetry::SolarWindsPropagator::TextMapPropagator.new)

      # add sw metrics processors (only record respone_time)
      txn_manager = TxnNameManager.new
      otlp_processor = SolarWindsAPM::OpenTelemetry::OTLPProcessor.new(txn_manager)

      @@config[:metrics_processor] = otlp_processor
      ::OpenTelemetry.tracer_provider.add_span_processor(otlp_processor)

      # collector, service and headers are used for http sampler get settings
      sampler_config = {
        tracing_mode: SolarWindsAPM::Config[:tracing_mode] || :enabled,
        trigger_trace_enabled: trigger_tracing_mode,
        transaction_settings: SolarWindsAPM::Config[:transaction_settings] || []
      }

      unless otlp_endpoint.nil?
        sampler_config.merge!({
                                collector: "https://#{ENV.fetch('SW_APM_COLLECTOR', 'apm.collector.cloud.solarwinds.com:443')}",
                                service: otlp_endpoint.service_name,
                                headers: "Bearer #{otlp_endpoint.token}"
                              })
      end

      sampler = is_lambda ? JsonSampler.new(sampler_config) : HttpSampler.new(sampler_config)

      ::OpenTelemetry.tracer_provider.sampler = ::OpenTelemetry::SDK::Trace::Samplers.parent_based(
        root: sampler,
        remote_parent_sampled: sampler,
        remote_parent_not_sampled: sampler
      )

      @@agent_enabled = true
      nil
    end

    def self.[](key)
      @@config[key.to_sym]
    end

    def self.agent_enabled
      @@agent_enabled
    end

    ##
    # tag_sql_enabled?
    #
    # SW_APM_TAG_SQL (true/false) takes precedence over Config[:tag_sql], which defaults to false.
    #
    def self.tag_sql_enabled?
      env_value = ENV.fetch('SW_APM_TAG_SQL', '').downcase
      return env_value == 'true' if %w[true false].include?(env_value)

      SolarWindsAPM::Config[:tag_sql] || false
    end

    ##
    # trigger_tracing_mode
    #
    # SW_APM_TRIGGER_TRACING_MODE (enabled/disabled) takes precedence over Config[:trigger_tracing_mode],
    # which defaults to :enabled.
    #
    def self.trigger_tracing_mode
      env_value = ENV.fetch('SW_APM_TRIGGER_TRACING_MODE', '').downcase
      return env_value.to_sym if %w[enabled disabled].include?(env_value)

      SolarWindsAPM::Config[:trigger_tracing_mode] || :enabled
    end

    ##
    # warn_service_key_service_name_deprecated
    #
    # The service name component of SW_APM_SERVICE_KEY ("<api_token>:<service_name>") is deprecated
    # but still honored as the lowest-precedence service name.
    #
    def self.warn_service_key_service_name_deprecated
      service_key = (ENV['SW_APM_SERVICE_KEY'] || SolarWindsAPM::Config[:service_key]).to_s
      return if service_key.partition(':').last.empty?

      SolarWindsAPM.logger.warn do
        "[#{name}/#{__method__}] The service name component of SW_APM_SERVICE_KEY is deprecated and will be removed in a future release. " \
          'Set the service name with OTEL_SERVICE_NAME or service.name in OTEL_RESOURCE_ATTRIBUTES instead.'
      end
    end

    ##
    # configured_resource_service_name
    #
    # The service.name given with in-code RESOURCE_ATTRIBUTES (a Resource or a Hash), or nil.
    #
    def self.configured_resource_service_name
      attributes = @@config_map[RESOURCE_ATTRIBUTES]
      attributes = attributes.attribute_enumerator.to_h if attributes.instance_of?(::OpenTelemetry::SDK::Resources::Resource)
      attributes['service.name']&.to_s if attributes.instance_of?(Hash)
    end

    ##
    # log_resolved_service_name
    #
    # Logs the final service.name at the default (info) level. Called before the SDK is configured, so that
    # the name is logged even if that fails. The resource is merged with the default one as the SDK does,
    # which is where service.name comes from in lambda.
    #
    def self.log_resolved_service_name(resource)
      service_name = ::OpenTelemetry::SDK::Resources::Resource.default.merge(resource).attribute_enumerator.to_h['service.name']
      SolarWindsAPM.logger.info { "[#{name}/#{__method__}] Resolved service name: #{service_name}" }
    end

    def self.resolve_response_propagator
      response_propagator  = SolarWindsAPM::OpenTelemetry::SolarWindsResponsePropagator::TextMapPropagator.new
      rack_setting         = @@config_map['OpenTelemetry::Instrumentation::Rack']

      if rack_setting
        if rack_setting[:response_propagators].instance_of?(Array)
          rack_setting[:response_propagators].append(response_propagator)
        elsif rack_setting[:response_propagators].nil?
          rack_setting[:response_propagators] = [response_propagator]
        else
          SolarWindsAPM.logger.warn do
            "[#{name}/#{__method__}] Rack response propagator resolve failed. Provided type #{rack_setting[:response_propagators].class}, please provide Array e.g. [#{rack_setting[:response_propagators]}]"
          end
        end
      else
        @@config_map['OpenTelemetry::Instrumentation::Rack'] = { response_propagators: [response_propagator] }
      end
    end

    #
    # Initialize with OpenTelemetry instrumentation options and resource attributes set in code
    #
    # Usage:
    #
    # Default using the use_all to load all instrumentation
    # But with specific instrumentation disabled, use {:enabled: false} in config
    # SolarWindsAPM::OTelConfig.initialize_with_config do |config|
    #   config["OpenTelemetry::Instrumentation::Rack"]  = {"a" => "b"}
    #   config["OpenTelemetry::Instrumentation::Dalli"] = {:enabled: false}
    #   config["RESOURCE_ATTRIBUTES"] = ::OpenTelemetry::Resource::Detector::GoogleCloudPlatform.detect
    # end
    #
    def self.initialize_with_config
      unless block_given?
        SolarWindsAPM.logger.warn do
          "[#{name}/#{__method__}] Block not given while doing in-code configuration. Agent disabled."
        end
        return
      end

      yield @@config_map

      if @@config_map.empty?
        SolarWindsAPM.logger.warn do
          "[#{name}/#{__method__}] No configuration given for in-code configuration. Agent disabled."
        end
        return
      end

      initialize
    end
  end
end
