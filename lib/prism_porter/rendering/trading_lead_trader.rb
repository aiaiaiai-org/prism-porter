# © 2026 aiaiaiai · aiaiaiai.org
# SPDX-License-Identifier: Apache-2.0

module PrismPorter
  module Rendering
    # The trader a card is about, as the lab's entity: its own id, a name and a picture gathered from
    # its sources, and the venues that know the trader. Beside it, the name this owner gave the trader.
    # Both are optional; nothing here is tied to one venue.
    module TradingLeadTrader
      R = TradingLeadReading
      KEYS = %w[avatar id identities name].freeze
      IDENTITY_KEYS = %w[code venue].freeze
      ID = /\A[1-9]\d{0,18}\z/
      VENUE = /\A[a-z][a-z0-9_-]{1,31}\z/

      module_function

      # What this owner called the trader, else the entity's name, else nil.
      def name(payload)
        text(payload["owner_label"]) || text(entity(payload)&.fetch("name"))
      end

      # The picture to show above the card, or nil. Only OKX's own image host is accepted for now.
      def avatar(payload)
        value = entity(payload)&.fetch("avatar")
        return nil if value.nil?

        match = value.is_a?(String) && R::AVATAR.match(value)
        R.invalid!("invalid trading lead trader picture") unless match
        match[:url]
      end

      def entity(payload)
        value = payload["trader"]
        return nil if value.nil?

        R.exact_keys!(value, KEYS, "trader")
        R.match(value["id"], ID)
        identities = value["identities"]
        listed = identities.is_a?(Array) && (1..16).cover?(identities.size)
        R.invalid!("invalid trading lead trader identities") unless listed
        identities.each { |item| identity!(item) }
        value
      end

      def identity!(item)
        R.exact_keys!(item, IDENTITY_KEYS, "trader identity")
        R.match(item["venue"], VENUE)
        R.match(item["code"], R::NAME)
      end

      def text(value)
        return nil if value.nil?

        valid = value.is_a?(String) && R::NAME.match?(value) && !value.strip.empty?
        R.invalid!("invalid trading lead trader name") unless valid
        value.strip
      end
    end
  end
end
