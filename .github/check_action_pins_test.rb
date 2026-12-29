require "minitest/autorun"
require_relative "check_action_pins"

class ActionPinsTest < Minitest::Test
  def test_codeql_advisory_and_fixed_release
    advisory = { "vulnerabilities" => [
      { "package" => { "ecosystem" => "" }, "vulnerable_version_range" => ">= 2.9.2" },
      { "package" => { "ecosystem" => "actions" }, "vulnerable_version_range" => ">= 4.0.0 and < 4.39.7" }
    ] }
    assert matches_advisory?("4.39.6", advisory)
    refute matches_advisory?("4.39.7", advisory)
    refute matches_advisory?("3.39.7", advisory)
    refute matches_advisory?("4.39.6", advisory.merge("withdrawn_at" => "2026-12-15"))
  end

  def test_multiple_intervals_and_comma_separators
    range = ">= 3.26.11 and <= 3.28.2, or >= 2.26.11 and < 3"
    assert affected?("2.27.0", range)
    assert affected?("3.28.2", range)
    refute affected?("3.28.3", range)
    refute affected?("4.1.3", ">= 4.0.0, < 4.1.3")
    assert_raises(ArgumentError) { affected?("4.1.3", "prior to last release") }
    assert_raises(ArgumentError) { affected?("4.1.3", "") }
  end

  def test_subactions_and_invalid_pins
    sha = "a" * 40
    yaml = "- uses: github/codeql-action/init@#{sha} # v4.39.7\n"
    assert_equal [["github/codeql-action", sha, "4.39.7"]], pins(yaml)
    assert_raises(ArgumentError) { pins(yaml.sub(sha, "v4")) }
    assert_raises(ArgumentError) { pins(yaml.sub(" # v4.39.7", "")) }
  end
end
