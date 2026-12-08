# © 2026 aiaiaiai · aiaiaiai.org
# SPDX-License-Identifier: Apache-2.0

module PrismPorter
  module Domain
    class Presentation
      # `preview_url` is a picture the channel may show above the text; only the first chunk carries it.
      Chunk = Data.define(:text, :position, :total, :preview_url) do
        def initialize(text:, position:, total:, preview_url: nil)
          super
        end

        def to_h
          base = { text: text, position: position, total: total }
          preview_url ? base.merge(preview_url: preview_url) : base
        end
      end

      attr_reader :text, :format, :preview_url

      def initialize(text:, format: "plain_text", preview_url: nil)
        unless text.is_a?(String) && text.valid_encoding? && !text.empty?
          raise InvalidInput, "presentation text must be nonblank UTF-8"
        end
        raise InvalidInput, "unsupported presentation format" unless format == "plain_text"

        @preview_url = picture(preview_url)
        @text = text.dup.freeze
        @format = format.freeze
        freeze
      end

      def to_h
        { format: format, text: text }
      end

      private

      def picture(value)
        return nil if value.nil?
        raise InvalidInput, "presentation picture must be an https address" unless value.match?(%r{\Ahttps://[^\s]{1,400}\z})

        value.dup.freeze
      end
    end
  end
end
