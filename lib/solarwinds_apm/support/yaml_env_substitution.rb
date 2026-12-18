# frozen_string_literal: true

# © 2026 SolarWinds Worldwide, LLC. All rights reserved.
#
# Licensed under the Apache License, Version 2.0 (the "License"); you may not use this file except in compliance with the License. You may obtain a copy of the License at:http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software distributed under the License is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied. See the License for the specific language governing permissions and limitations under the License.

require 'yaml'

module SolarWindsAPM
  ##
  # YamlEnvSubstitution
  #
  # Loads YAML content and expands environment variable references in scalar values, following the
  # OpenTelemetry configuration data model:
  # https://github.com/open-telemetry/opentelemetry-specification/blob/main/specification/configuration/data-model.md#environment-variable-substitution
  #
  # References are expanded in the parsed document rather than in the raw text, so mapping keys are never
  # expanded, and environment variable values can't inject YAML structure or further references.
  # The type of an unquoted value is resolved after expansion, e.g. <tt>${TRACING_ENABLED:-false}</tt>
  # is the boolean false, while <tt>"${TRACING_ENABLED:-false}"</tt> is the string "false".
  #
  module YamlEnvSubstitution
    class InvalidReferenceError < StandardError; end

    SUBSTITUTION_REF = /\$\{([^}\n]+)\}/
    ENV_SUBSTITUTION = /\A(?<name>[a-zA-Z_][a-zA-Z0-9_]*)(?::-(?<default>[^\n]*))?\z/
    ENV_PREFIX = 'env:'

    def self.safe_load(content)
      document = Psych.parse(content)
      return unless document

      expand_node(document)
      class_loader = Psych::ClassLoader::Restricted.new(%w[Date Time], [])
      Psych::Visitors::ToRuby.new(Psych::ScalarScanner.new(class_loader), class_loader).accept(document)
    end

    # Expands the environment variable references of a single scalar value.
    def self.expand(value)
      return value unless value.include?('$')

      # Splitting on the escape sequence first keeps the resulting '$' from starting a reference
      value.split('$$', -1).map { |segment| segment.gsub(SUBSTITUTION_REF) { resolve(Regexp.last_match(1)) } }.join('$')
    end

    def self.expand_node(node)
      case node
      when Psych::Nodes::Scalar
        node.value = expand(node.value)
      when Psych::Nodes::Mapping
        node.children.each_slice(2) { |_key, value| expand_node(value) }
      else
        Array(node.children).each { |child| expand_node(child) }
      end
    end
    private_class_method :expand_node

    def self.resolve(reference)
      match = ENV_SUBSTITUTION.match(reference) || ENV_SUBSTITUTION.match(reference.delete_prefix(ENV_PREFIX))
      raise InvalidReferenceError, "Invalid environment variable reference ${#{reference}}" unless match

      env_value = ENV.fetch(match[:name], '')
      env_value.empty? && match[:default] ? match[:default] : env_value
    end
    private_class_method :resolve
  end
end
