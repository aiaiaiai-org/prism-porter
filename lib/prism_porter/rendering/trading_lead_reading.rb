# © 2026 aiaiaiai · aiaiaiai.org
# SPDX-License-Identifier: Apache-2.0

require "time"

module PrismPorter
  module Rendering
    # Strict reading shared by the three Trading Lab lead cards (opening, close, losing streak).
    # Every reader raises InvalidArtifact on anything it does not know, so a card never shows a
    # value the lab did not state.
    module TradingLeadReading
      TRADER = /\A(?:[A-Za-z0-9]{16}|[0-9]{18})\z/
      INSTRUMENT = /\A[A-Z0-9]{1,20}-[A-Z0-9]{2,10}-SWAP\z/
      POSITIVE = /\A\d{1,15}(?:\.\d{1,12})?\z/
      SIGNED = /\A-?\d{1,9}(?:\.\d{1,12})?\z/
      FRACTION = /\A(?:0(?:\.\d{1,12})?|1(?:\.0{1,12})?)\z/
      TIMESTAMP = /\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,6})?Z\z/
      SIDES = { "long" => "LONG", "short" => "SHORT" }.freeze
      VERDICTS = %w[insufficient_data not_copyable mixed rarely_misses].freeze
      RECORD_KEYS = %w[verdict trades_measured min_trades hit_rate hit_rate_lower_bound average_return].sort.freeze
      # What the lab may add to any card: the trader's name and the picture OKX shows for them. Both
      # are optional; a card without them reads as it always did.
      EXTRA_KEYS = %w[trader_name trader_avatar].freeze
      NAME = /\A[^[:cntrl:]]{1,64}\z/
      AVATAR = %r{\A(?<url>https://static\.okx\.com/[A-Za-z0-9/_.-]{1,200})\z}
      STAKE_KEYS = %w[leverage margin size open_price].sort.freeze

      module_function

      def invalid!(message)
        raise InvalidArtifact, message
      end

      def match(value, pattern)
        invalid!("invalid trading lead field") unless value.is_a?(String) && pattern.match?(value)

        value
      end

      def optional(value, pattern)
        value.nil? ? nil : match(value, pattern)
      end

      def timestamp(value)
        Time.iso8601(match(value, TIMESTAMP)).utc
      rescue ArgumentError
        invalid!("invalid trading lead timestamp")
      end

      def integer(value, range)
        invalid!("invalid trading lead count") unless value.is_a?(Integer) && range.cover?(value)

        value
      end

      # The envelope every card shares: a hash with exactly `keys`, of the schema, from OKX.
      def contract?(payload, schema, keys)
        payload.is_a?(Hash) && base_keys(payload) == keys &&
          payload["schema_version"] == schema && payload["venue"] == "OKX"
      end

      def base_keys(payload)
        (payload.keys - EXTRA_KEYS).sort
      end

      # The trader as the card names them: "Name (…90FC)" when the lab gave a name, else the full code.
      def trader_label(payload)
        code = trader(payload)
        name = payload["trader_name"]
        return code if name.nil?

        valid = name.is_a?(String) && NAME.match?(name) && !name.strip.empty?
        invalid!("invalid trading lead trader name") unless valid
        "#{name.strip} (…#{code[-4..]})"
      end

      # The picture to show above the card, or nil. Only OKX's own image host is accepted.
      def avatar(payload)
        value = payload["trader_avatar"]
        return nil if value.nil?

        match = value.is_a?(String) && AVATAR.match(value)
        invalid!("invalid trading lead trader picture") unless match
        match[:url]
      end

      def exact_keys!(value, keys, what)
        invalid!("invalid trading lead #{what}") unless value.is_a?(Hash) && value.keys.sort == keys
      end

      def trader(payload)
        match(payload["trader_code"], TRADER)
      end

      def instrument(payload)
        match(payload["instrument"], INSTRUMENT)
      end

      def side(payload)
        SIDES.fetch(payload["side"]) { invalid!("unknown trading side") }
      end

      def stake(value)
        exact_keys!(value, STAKE_KEYS, "stake")
        value.transform_values { |item| optional(item, POSITIVE) }
      end

      # The trader's record next to a notification: the verdict and the numbers it rests on.
      def record(value)
        exact_keys!(value, RECORD_KEYS, "record")
        invalid!("unknown trader verdict") unless VERDICTS.include?(value["verdict"])
        integer(value["trades_measured"], 0..1_000_000)
        integer(value["min_trades"], 1..1_000_000)
        %w[hit_rate hit_rate_lower_bound].each { |key| optional(value[key], FRACTION) }
        optional(value["average_return"], SIGNED)
        value
      end
    end
  end
end
