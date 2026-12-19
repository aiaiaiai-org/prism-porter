# © 2026 aiaiaiai · aiaiaiai.org
# SPDX-License-Identifier: Apache-2.0

module PrismPorter
  module Rendering
    # One page of a lead trader's closed trades, newest close first, under a summary of every trade
    # the filter admits. Porter checks the order it receives and refuses one it would have to
    # correct; it never sorts or drops a trade. It states results and carries no order instruction.
    class TradingTraderTradesRenderer
      R = TradingLeadReading
      T = TradingLeadText
      SCHEMA = "trading-lab.trader-trades.v1".freeze
      KEYS = %w[schema_version venue trader_code filter observed_at summary trades next_before].sort.freeze
      FILTER_KEYS = %w[instrument side since].sort.freeze
      FILTER_INSTRUMENT = /\A[A-Z0-9]{1,20}(?:-[A-Z0-9]{1,20}){0,3}\z/
      PERIODS = { "7d" => "7 днів", "30d" => "30 днів", "90d" => "90 днів" }.freeze
      CURSOR = /\A[0-9]{1,20}-[0-9]{1,24}\z/

      def render(envelope)
        payload = envelope.payload
        R.invalid!("unsupported trader trades") unless R.contract?(payload, SCHEMA, KEYS)
        R.timestamp(payload["observed_at"])
        trades = TradingTraderTradesContract.trades!(payload["trades"])
        lines = [head(payload), summary_line(payload["summary"]), "", *body(trades)]
        lines += ["", "Далі старіші угоди."] if R.optional(payload["next_before"], CURSOR)
        Domain::Presentation.new(text: lines.join("\n"), preview_url: nil)
      end

      private

      def head(payload)
        ["📋 Угоди · трейдер #{T.who(payload)}", *filter_parts(payload["filter"])].join(" · ")
      end

      def filter_parts(filter)
        R.exact_keys!(filter, FILTER_KEYS, "filter")
        instrument = R.optional(filter["instrument"], FILTER_INSTRUMENT)
        side = filter["side"] && R.side(filter)
        period = filter["since"] && PERIODS.fetch(filter["since"]) { R.invalid!("unknown trades period") }
        [instrument && T.asset(instrument), side, period].compact
      end

      def body(trades)
        trades.empty? ? ["Угод за цим фільтром немає."] : trades.map { |trade| trade_line(trade) }
      end

      def summary_line(summary)
        TradingTraderTradesContract.summary!(summary)
        closed = summary["trades_closed"]
        hit = summary["hit_rate"]
        ["#{closed} #{T.plural(closed, 'угода', 'угоди', 'угод')}",
         "оцінено #{summary['trades_measured']}/#{closed}",
         hit && "прибуткові симуляції #{T.percent(hit, digits: 0, signed: false)}%",
         per_trade("підписник", summary["average_return"]),
         per_trade("трейдер (зіставні)", summary["trader_average_return"])].compact.join(" · ")
      end

      def per_trade(who, value)
        value && "#{who} #{T.percent(value)}%/угоду"
      end

      # 18.12 20:23 · 🟢 LONG MU · 20× · 793.22 → 802.23 · +1.14% (на маржу +22.72%) · підписник +1.90%
      def trade_line(trade)
        stake = R.stake(trade["stake"])
        closed = R.timestamp(trade["exchange_closed_at"]).strftime("%d.%m %H:%M")
        path = "#{T.plain(stake['open_price'] || '—')} → #{T.plain(trade['close_price'] || '—')}"
        [closed, T.position_head(trade, stake), path, trader_result(trade), follower_result(trade)].compact.join(" · ")
      end

      def trader_result(trade)
        return unless trade["trader_return"]

        result = "#{T.percent(trade['trader_return'])}%"
        levered = trade["trader_return_levered"]
        levered ? "#{result} (≈ #{T.percent(levered)}% на маржу до комісій)" : result
      end

      def follower_result(trade)
        result = trade["follower_return"]
        result ? "підписник #{T.percent(result)}%" : "підписник не оцінено"
      end
    end
  end
end
