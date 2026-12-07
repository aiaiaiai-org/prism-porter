# © 2026 aiaiaiai · aiaiaiai.org
# SPDX-License-Identifier: Apache-2.0

require_relative "trading_weekly_digest_validation"

module PrismPorter
  module Rendering
    # v2: the producer ranks a cohort by OKX's own seven-day return and, separately, by closed positions.
    # Porter checks the evidence and its order; it never ranks or drops anyone itself.
    class TradingWeeklyDigestV2
      SCHEMA = "prism.trading-weekly-digest.v2".freeze
      SOURCE = "okx_public_lead_traders".freeze
      MAX_COHORT = 50
      include TradingWeeklyDigestValidation

      def render(payload)
        raise InvalidArtifact, "unsupported weekly digest" unless payload["source"] == SOURCE

        from, to = window(payload["window"])
        body = heading(from, to, cohort(payload)) + sections(payload, to)
        body.concat(news(payload["news"], from, to))
        Domain::Presentation.new(text: body.join("\n"))
      end

      private

      def sections(payload, to)
        best = ranked(payload["best"], "Найрезультативніші за дохідністю",
                      "Немає трейдерів з додатною дохідністю.") do |row|
          best_row(row, to)
        end
        active = ranked(payload["active"], "Найактивніші за закритими позиціями",
                        "Закритих позицій у вибірці не було.") do |row|
          active_row(row)
        end
        missing = payload["unavailable"]
        best + [""] + active + (missing.positive? ? ["Без даних OKX: #{missing} з #{payload['cohort']}."] : [])
      end

      # Each row yields [sort key, line]; the producer's order must already be non-increasing.
      def ranked(rows, title, empty, &)
        entries = array(rows).map(&)
        raise InvalidArtifact, "weekly digest ranking is out of order" unless entries.each_cons(2).all? do |a, b|
          a[0] >= b[0]
        end
        raise InvalidArtifact, "duplicate trader" unless unique?(rows)

        lines = entries.each_with_index.map { |(_, line), index| "#{index + 1}. #{line}" }
        [title, *(lines.empty? ? [empty] : lines)]
      end

      def cohort(payload)
        size, unavailable = payload.values_at("cohort", "unavailable")
        valid = size.is_a?(Integer) && (1..MAX_COHORT).cover?(size) && unavailable.is_a?(Integer) &&
                (0..size).cover?(unavailable)
        raise InvalidArtifact, "invalid weekly digest cohort" unless valid

        size
      end

      def heading(from, to, cohort)
        period = "#{from.strftime('%d.%m')}–#{to.strftime('%d.%m')} UTC"
        ["Дайджест за 7 днів · #{period}", "За даними OKX · вибірка: #{cohort} трейдерів", ""]
      end

      def best_row(row, to)
        code, ratio, pnl = valid_best(row, to)
        [ratio, "…#{code[-4, 4]} · +#{fixed(ratio * 100)}% · #{signed(Rational(pnl))} USDT"]
      end

      def valid_best(row, to)
        raise InvalidArtifact, "invalid trader" unless row.is_a?(Hash) && valid_code?(row["unique_code"])

        ratio, pnl = row.values_at("pnl_ratio", "pnl_usdt")
        raise InvalidArtifact, "invalid trader return" unless positive_amount?(ratio) && signed_amount?(pnl)
        raise InvalidArtifact, "return is newer than the issue" if timestamp(row["as_of"]) > to

        [row["unique_code"], Rational(ratio), pnl]
      end

      def active_row(row)
        valid = row.is_a?(Hash) && valid_code?(row["unique_code"]) && row["closed_count"].is_a?(Integer) &&
                (1..100_000).cover?(row["closed_count"]) && [true, false].include?(row["complete"])
        raise InvalidArtifact, "invalid active trader" unless valid

        count = "#{row['closed_count']}#{'+' unless row['complete']}"
        [row["closed_count"], "…#{row['unique_code'][-4, 4]} · закрито: #{count}"]
      end

      def unique?(rows)
        codes = rows.map { |row| row["unique_code"] }
        codes.uniq.size == codes.size
      end

      def signed_amount?(value)
        value.is_a?(String) && /\A-?\d{1,32}(?:\.\d{1,32})?\z/.match?(value)
      end

      def signed(value)
        "#{value.negative? ? '−' : '+'}#{fixed(value.abs)}"
      end

      def fixed(value)
        whole, cents = (value * 100).round.divmod(100)
        "#{whole}.#{format('%02d', cents)}"
      end

      def news(items, from, to)
        rows = array(items).map { |item| news_item(item, from, to) }
        rows.empty? ? [] : ["", "Новини", *rows]
      end

      def news_item(item, from, to)
        raise InvalidArtifact, "invalid source" unless item.is_a?(Hash) && valid_title?(item["title"])

        validate_source_url(item["url"])
        date = timestamp(item["published_at"])
        raise InvalidArtifact, "source is outside the issue window" unless from <= date && date < to

        "• #{item['title'].strip}\n  #{item['url']}"
      end
    end
  end
end
