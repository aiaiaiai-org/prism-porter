# © 2026 aiaiaiai · aiaiaiai.org
# SPDX-License-Identifier: Apache-2.0

require_relative "trading_weekly_digest_validation"
require_relative "trading_weekly_digest_v2"

module PrismPorter
  module Rendering
    # A producer supplies an issue; Porter reports the evidence without choosing candidates or recipients.
    class TradingWeeklyDigestRenderer
      SCHEMA = "prism.trading-weekly-digest.v1".freeze
      SOURCE = "okx_public_closed_swap_positions".freeze
      include TradingWeeklyDigestValidation

      def render(envelope)
        payload = envelope.payload
        return TradingWeeklyDigestV2.new.render(payload) if v2?(payload)

        render_v1(payload)
      end

      private

      def v2?(payload)
        payload.is_a?(Hash) && payload["schema_version"] == TradingWeeklyDigestV2::SCHEMA
      end

      def render_v1(payload)
        validate_schema(payload)
        from, to = window(payload["window"])
        traders, omitted = participants(payload)
        body = heading(from, to) + trader_lines(traders, omitted, payload.fetch("candidates"))
        body.concat(news_lines(payload["news"], from, to))
        Domain::Presentation.new(text: body.join("\n"))
      end

      def validate_schema(payload)
        return if payload["schema_version"] == SCHEMA && payload["source"] == SOURCE

        raise InvalidArtifact, "unsupported weekly digest"
      end

      def participants(payload)
        traders = array(payload["traders"])
        omitted = omissions(payload["omitted_traders"])
        validate_candidate_count(payload["candidates"], traders.size + omitted.size)
        [traders, omitted]
      end

      def validate_candidate_count(count, explained)
        return if count.is_a?(Integer) && (1..10).cover?(count) && explained <= count

        raise InvalidArtifact, "invalid weekly digest candidate count"
      end

      def heading(from, to)
        period = "#{from.strftime('%d.%m')}–#{to.strftime('%d.%m')} UTC"
        ["Дайджест за 7 днів · #{period}", "", "Реалізований результат трейдерів OKX"]
      end

      def trader_lines(traders, omitted, count)
        rows = traders.map.with_index(1) { |row, index| trader(row, index) }
        codes = traders.map { |row| row["unique_code"] } + omitted
        raise InvalidArtifact, "duplicate trader" unless codes.uniq.size == codes.size

        rows << "Немає підтверджених додатних результатів у вибірці." if rows.empty?
        rows << "Поза рейтингом через брак даних: #{omitted.size} з #{count}." unless omitted.empty?
        rows
      end

      def trader(value, index)
        raise InvalidArtifact, "invalid trader" unless value.is_a?(Hash)

        code, pnl, count = value.values_at("unique_code", "pnl_usdt", "closed_count")
        raise InvalidArtifact, "invalid trader" unless valid_trader?(code, pnl, count)

        "#{index}. …#{code[-4, 4]} · +#{amount(pnl)} USDT · закрито: #{count}"
      end

      def amount(pnl)
        whole, cents = (Rational(pnl) * 100).round.divmod(100)
        "#{whole}.#{format('%02d', cents)}"
      end

      def valid_trader?(code, pnl, count)
        valid_code?(code) && count.is_a?(Integer) && (1..100).cover?(count) && positive_amount?(pnl)
      end

      def omissions(values)
        reasons = %w[partial_history missing_pnl upstream_unavailable]
        array(values, max: 10).map do |row|
          code = row.is_a?(Hash) && row["unique_code"]
          raise InvalidArtifact, "invalid omission" unless valid_code?(code) && reasons.include?(row["reason"])

          code
        end
      end

      def news_lines(news, from, to)
        links = array(news).map { |item| source(item, from, to) }
        links.empty? ? [] : ["", "Новини", *links]
      end

      def source(value, from, to)
        raise InvalidArtifact, "invalid source" unless value.is_a?(Hash)

        title, url, published = value.values_at("title", "url", "published_at")
        raise InvalidArtifact, "invalid source title" unless valid_title?(title)

        validate_source_url(url)
        date = timestamp(published)
        raise InvalidArtifact, "source is outside the issue window" unless from <= date && date < to

        "• #{title.strip}\n  #{url}"
      end
    end
  end
end
