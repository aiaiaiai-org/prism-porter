# © 2026 aiaiaiai · aiaiaiai.org
# SPDX-License-Identifier: Apache-2.0

module PrismPorter
  module Rendering
    # The same confirmed close as TradingLeadCloseRenderer, for a public social post: one simulated
    # follower result, said to be simulated and to be one chosen case. It names neither the trader nor
    # the owner's label for them, and has nothing to say when the follower's result was not measured.
    class TradingLeadClosePostRenderer < TradingLeadCloseRenderer
      SOURCE = "Trading Lab · паперове спостереження за угодою лід-трейдера OKX, не реальна угода автора.".freeze
      CASE = "Один вибраний кейс: не статистика, не обіцянка доходу й не порада.".freeze

      def render(envelope)
        payload = envelope.payload
        validate_contract(payload)
        # The extras are not shown, and still fail closed.
        R.trader(payload)
        R.avatar(payload)
        R.trader_name(payload)
        R.invalid!("a post needs a measured follower result") if payload["follower_return"].nil?
        stake = R.stake(payload["stake"])
        closed = R.timestamp(payload["exchange_closed_at"])
        Domain::Presentation.new(text: post(payload, stake, closed))
      end

      private

      def post(payload, stake, closed)
        result = payload["follower_return"]
        head = "#{R.side(payload)} #{T.asset(R.instrument(payload))}#{TradingLeadPricePath.outcome(result)}"
        [head, "#{T.percent(result)}% · симуляція підписника, без плеча, після комісій",
         "Ціна трейдера: #{price(stake['open_price'])} → #{price(payload['close_price'])}",
         timing(payload, closed), "", SOURCE, CASE].join("\n")
      end

      def price(value)
        TradingLeadPricePath.price(value)
      end
    end
  end
end
