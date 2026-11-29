# © 2026 aiaiaiai · aiaiaiai.org
# SPDX-License-Identifier: Apache-2.0

require "test_helper"
require "stringio"

class CLITest < Minitest::Test
  def digest_payload(subject: "Hello")
    {
      "schema_version" => "prism-mail.digest.v1",
      "mode" => "extractive",
      "mailbox_id" => "box",
      "window" => { "since" => "2026-09-13T00:00:00Z", "before" => "2026-09-14T00:00:00Z" },
      "matched_count" => 1,
      "selected_count" => 1,
      "omitted_count" => 0,
      "entries" => [
        {
          "kind" => "source_excerpt",
          "evidence" => {
            "id" => "m1", "mailbox_id" => "box", "sender" => "a@example.test",
            "subject" => subject, "received_at" => "2026-09-13T04:00:00Z"
          }
        }
      ]
    }
  end

  def request(artifact_kind: "mail.digest", payload: digest_payload, **overrides)
    {
      "schema_version" => "prism-porter.request.v1",
      "artifact" => { "artifact_kind" => artifact_kind, "artifact_id" => "artifact-1", "payload" => payload },
      "routes" => [
        {
          "artifact_kind" => artifact_kind,
          "logical_context" => { "workspace" => "NEW_OCEAN", "channel" => "MAIL" }
        }
      ]
    }.merge(overrides.transform_keys(&:to_s))
  end

  def run_cli(body)
    output = StringIO.new
    errors = StringIO.new
    status = PrismPorter::CLI.run(input: StringIO.new(body), output: output, errors: errors)
    [status, output.string, errors.string]
  end

  def test_worker_returns_versioned_transport_neutral_delivery_intent
    status, output, errors = run_cli(JSON.generate(request))
    payload = JSON.parse(output)

    assert_equal 0, status
    assert_empty errors
    assert_equal "prism-porter.delivery-intent.v1", payload.fetch("schema_version")
    assert_equal "NEW_OCEAN", payload.dig("logical_context", "workspace")
    assert_equal "MAIL", payload.dig("logical_context", "channel")
    assert_equal "plain_text", payload.dig("presentation", "format")
    assert_match(/\A[0-9a-f]{64}\z/, payload.fetch("idempotency_key"))
    refute_includes output, "chat_id"
    refute_includes output, "message_thread_id"
  end

  def test_paper_opening_renders_deterministically_without_identifiers_for_delivery
    payload = {
      "schema_version" => "trading-lab.lead-opening.v1",
      "venue" => "OKX", "trader_code" => "CEB867A1A00B6682", "instrument" => "BTC-USDT-SWAP", "side" => "long",
      "exchange_opened_at" => "2026-11-28T11:59:40.000000Z", "observed_at" => "2026-11-28T12:00:00.000000Z",
      "detection_lag_seconds" => "20.000"
    }
    source = request(artifact_kind: "trading.lead-opening", payload: payload)
    status, output, errors = run_cli(JSON.generate(source))
    assert_equal 0, status
    assert_empty errors
    assert_includes JSON.parse(output).fetch("chunks").first.fetch("text"), "OKX · BTC-USDT-SWAP · LONG"
    assert_equal output, run_cli(JSON.generate(source))[1]
    refute_includes output, "owner_ref"

    private_payload = payload.merge("owner_ref" => "private")
    private_request = request(artifact_kind: "trading.lead-opening", payload: private_payload)
    status, output, errors = run_cli(JSON.generate(private_request))
    assert_equal [1, "", "InvalidArtifact"], [status, output, JSON.parse(errors).fetch("error")]

    payload["detection_lag_seconds"] = "40.000"
    status, output, errors = run_cli(JSON.generate(source))
    assert_equal [1, "", "InvalidArtifact"], [status, output, JSON.parse(errors).fetch("error")]
  end

  def test_worker_chunking_is_lossless_and_positioned
    source = request(payload: digest_payload(subject: "x" * 300), chunk_max_chars: 64)
    status, output, = run_cli(JSON.generate(source))
    payload = JSON.parse(output)
    chunks = payload.fetch("chunks")

    assert_equal 0, status
    assert_operator chunks.length, :>, 1
    assert_equal((1..chunks.length).to_a, chunks.map { |chunk| chunk.fetch("position") })
    assert(chunks.all? { |chunk| chunk.fetch("total") == chunks.length && chunk.fetch("text").length <= 64 })
  end

  def test_worker_fails_closed_for_invalid_contracts
    status, output, errors = run_cli("not-json")
    assert_equal 1, status
    assert_empty output
    assert_equal "invalid_json", JSON.parse(errors).fetch("error")

    invalid = request
    invalid["schema_version"] = "unknown"
    status, output, errors = run_cli(JSON.generate(invalid))
    assert_equal 1, status
    assert_empty output
    assert_equal "InvalidInput", JSON.parse(errors).fetch("error")

    missing_route = request
    missing_route["routes"] = [{ "artifact_kind" => "mail.invitation",
                                 "logical_context" => { "workspace" => "NEW_OCEAN", "channel" => "MAIL" } }]
    status, output, errors = run_cli(JSON.generate(missing_route))
    assert_equal 1, status
    assert_empty output
    assert_equal "RouteNotFound", JSON.parse(errors).fetch("error")
  end

  def test_worker_enforces_input_byte_limit
    status, output, errors = run_cli("x" * (PrismPorter::CLI::MAX_INPUT_BYTES + 1))

    assert_equal 1, status
    assert_empty output
    assert_equal "InvalidInput", JSON.parse(errors).fetch("error")
  end
end
