# © 2026 aiaiaiai · aiaiaiai.org
# SPDX-License-Identifier: Apache-2.0

module PrismPorter
  module Rendering
    # Strict reading of a trader-trades page's summary and trades. Raises InvalidArtifact on anything
    # it does not know, and on a page that is not newest close first.
    module TradingTraderTradesContract
      R = TradingLeadReading
      COUNTS = %w[trades_closed trades_measured wins losses].freeze
      RATES = %w[average_return total_return trader_average_return].freeze
      SUMMARY_KEYS = (COUNTS + RATES + %w[hit_rate]).sort.freeze
      RETURNS = %w[trader_return trader_return_levered follower_return].freeze
      TRADE_KEYS = (RETURNS + %w[
        sub_position_id instrument side stake close_price exchange_opened_at exchange_closed_at held_seconds
        follower_unmeasured_reason
      ]).sort.freeze
      POSITION = /\A[0-9]{1,24}\z/
      HELD = /\A\d{1,9}\z/
      PAGE = 20
      REASONS = TradingLeadCloseRenderer::REASONS

      module_function

      def summary!(summary)
        R.exact_keys!(summary, SUMMARY_KEYS, "summary")
        closed = R.integer(summary["trades_closed"], 0..1_000_000)
        measured = R.integer(summary["trades_measured"], 0..closed)
        %w[wins losses].each { |key| R.integer(summary[key], 0..measured) }
        R.optional(summary["hit_rate"], R::FRACTION)
        RATES.each { |key| R.optional(summary[key], R::SIGNED) }
      end

      def trades!(trades)
        R.invalid!("invalid trader trades page") unless trades.is_a?(Array) && trades.size <= PAGE
        closes = trades.map { |trade| validate_trade(trade) }
        newest_first = closes.each_cons(2).all? { |newer, older| newer >= older }
        R.invalid!("trader trades are not newest first") unless newest_first
        trades
      end

      # Returns OKX's close time, by which the page must be ordered.
      def validate_trade(trade)
        R.exact_keys!(trade, TRADE_KEYS, "trade")
        R.match(trade["sub_position_id"], POSITION)
        R.instrument(trade)
        R.side(trade)
        R.stake(trade["stake"])
        validate_results(trade)
        trade["exchange_opened_at"] && R.timestamp(trade["exchange_opened_at"])
        R.timestamp(trade["exchange_closed_at"])
      end

      def validate_results(trade)
        R.optional(trade["close_price"], R::POSITIVE)
        R.optional(trade["held_seconds"], HELD)
        RETURNS.each { |key| R.optional(trade[key], R::SIGNED) }
        reason = trade["follower_unmeasured_reason"]
        R.invalid!("unknown follower reason") unless reason.nil? || REASONS.key?(reason)
        R.invalid!("a follower result and its absence together") if trade["follower_return"].nil? == reason.nil?
      end
    end
  end
end
