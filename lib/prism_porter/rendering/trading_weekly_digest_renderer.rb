# © 2026 aiaiaiai · aiaiaiai.org
# SPDX-License-Identifier: Apache-2.0

require "bigdecimal"
require "time"
require "uri"

module PrismPorter
  module Rendering
    # A producer supplies an issue; Porter reports the evidence without choosing candidates or recipients.
    class TradingWeeklyDigestRenderer
      SCHEMA = "prism.trading-weekly-digest.v1".freeze
      SOURCE = "okx_public_closed_swap_positions".freeze
      CODE = /\A(?:[0-9A-Za-z]{16}|[0-9]{18})\z/
      UTC = /\A\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:\.\d{1,3})?Z\z/

      def render(envelope)
        payload = envelope.payload
        unless payload["schema_version"] == SCHEMA && payload["source"] == SOURCE
          raise InvalidArtifact, "unsupported weekly digest"
        end
        from, to = window(payload["window"])
        traders = array(payload["traders"])
        omitted = omissions(payload["omitted_traders"])
        candidates = payload["candidates"]
        unless candidates.is_a?(Integer) && (1..10).cover?(candidates) && traders.size + omitted.size <= candidates
          raise InvalidArtifact, "invalid weekly digest candidate count"
        end
        rows = traders.map.with_index(1) { |row, index| trader(row, index) }
        codes = traders.map { |row| row["unique_code"] } + omitted
        raise InvalidArtifact, "duplicate trader" unless codes.uniq.size == codes.size

        links = array(payload["news"]).map { |item| source(item, from, to) }
        lines = ["Дайджест за 7 днів · #{from.strftime('%d.%m')}–#{to.strftime('%d.%m')} UTC", "", "Реалізований результат трейдерів OKX"]
        lines.concat(rows.empty? ? ["Немає підтверджених додатних результатів у вибірці."] : rows)
        lines << "Поза рейтингом через брак даних: #{omitted.size} з #{candidates}." unless omitted.empty?
        lines.concat(["", "Новини", *links]) unless links.empty?
        Domain::Presentation.new(text: lines.join("\n"))
      end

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

      def trader(value, index)
        raise InvalidArtifact, "invalid trader" unless value.is_a?(Hash)
        code, pnl, count = value.values_at("unique_code", "pnl_usdt", "closed_count")
        unless code.is_a?(String) && CODE.match?(code) &&
               pnl.is_a?(String) && /\A\d{1,32}(?:\.\d{1,32})?\z/.match?(pnl) && BigDecimal(pnl).positive? &&
               count.is_a?(Integer) && (1..100).cover?(count)
          raise InvalidArtifact, "invalid trader"
        end
        "#{index}. …#{code[-4, 4]} · +#{format('%.2f', BigDecimal(pnl))} USDT · закрито: #{count}"
      end

      def omissions(values)
        array(values, max: 10).map do |row|
          code = row.is_a?(Hash) && row["unique_code"]
          unless code.is_a?(String) && CODE.match?(code) && %w[partial_history missing_pnl upstream_unavailable].include?(row["reason"])
            raise InvalidArtifact, "invalid omission"
          end
          code
        end
      end

      def source(value, from, to)
        raise InvalidArtifact, "invalid source" unless value.is_a?(Hash)
        title, url, published = value.values_at("title", "url", "published_at")
        unless title.is_a?(String) && (1..160).cover?(title.strip.length) && !title.match?(/[[:cntrl:]]/) &&
               url.is_a?(String) && url.bytesize <= 500
          raise InvalidArtifact, "invalid source"
        end
        uri = URI.parse(url)
        date = timestamp(published)
        unless uri.is_a?(URI::HTTPS) && !uri.host.to_s.empty? && !uri.userinfo && from <= date && date < to
          raise InvalidArtifact, "invalid source"
        end
        "• #{title.strip}\n  #{url}"
      rescue URI::InvalidURIError
        raise InvalidArtifact, "invalid source URL"
      end
    end
  end
end
