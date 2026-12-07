# © 2026 aiaiaiai · aiaiaiai.org
# SPDX-License-Identifier: Apache-2.0

require "bigdecimal"
require "time"
require "uri"

module PrismPorter
  module Rendering
    module TradingWeeklyDigestValidation
      CODE = /\A(?:[0-9A-Za-z]{16}|[0-9]{18})\z/
      UTC = /\A\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:\.\d{1,3})?Z\z/

      private

      def window(value)
        raise InvalidArtifact, "invalid weekly digest window" unless value.is_a?(Hash)

        from, to = value.values_at("from", "to").map { |date| timestamp(date) }
        raise InvalidArtifact, "invalid weekly digest window" unless to - from == 7 * 86_400

        [from, to]
      end

      def timestamp(value)
        raise InvalidArtifact, "expected UTC timestamp" unless value.is_a?(String) && UTC.match?(value)

        Time.iso8601(value)
      rescue ArgumentError
        raise InvalidArtifact, "invalid UTC timestamp"
      end

      def array(value, max: 3)
        raise InvalidArtifact, "invalid weekly digest entries" unless value.is_a?(Array) && value.size <= max

        value
      end

      def positive_amount?(pnl)
        pnl.is_a?(String) && /\A\d{1,32}(?:\.\d{1,32})?\z/.match?(pnl) && BigDecimal(pnl).positive?
      end

      def valid_code?(code)
        code.is_a?(String) && CODE.match?(code)
      end

      def valid_title?(title)
        title.is_a?(String) && (1..160).cover?(title.strip.length) && !title.match?(/[[:cntrl:]]/)
      end

      def validate_source_url(url)
        raise InvalidArtifact, "invalid source URL" unless url.is_a?(String) && url.bytesize <= 500

        uri = URI.parse(url)
        return if uri.is_a?(URI::HTTPS) && !uri.host.to_s.empty? && !uri.userinfo

        raise InvalidArtifact, "invalid source URL"
      rescue URI::InvalidURIError
        raise InvalidArtifact, "invalid source URL"
      end
    end
  end
end
