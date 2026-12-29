require "json"
require "open3"
require "rubygems"
require "yaml"

# Dependabot alerts do not match full SHAs. Read the release comment at
# each YAML node, then verify the tag against the actual pin before using it.
def pins(source)
  lines = source.lines
  result = []
  Psych.parse(source).each do |node|
    next unless node.mapping?

    node.children.each_slice(2) do |key, ref|
      next unless key.scalar? && key.value == "uses"

      pin = ref.scalar? && ref.value.match(%r{\A([\w-]+/[\w-][\w.-]*)(?:/[\w./-]+)?@([a-f0-9]{40})\z})
      tag = lines[ref.end_line][ref.end_column..-1].match(/\A\s+# v(\d+\.\d+\.\d+)\s*\z/)
      raise ArgumentError, "Expected a full SHA and # vX.Y.Z on line #{ref.start_line + 1}" unless pin && tag

      result << [pin[1], pin[2], tag[1]]
    end
  end
  result
end

def affected?(version, range)
  raise ArgumentError, "Missing advisory range" if range.to_s.strip.empty?

  range.split(/,?\s+or\s+|\|\|/i, -1).any? do |interval|
    bounds = interval.split(/\s+and\s+|,/i, -1).map(&:strip)
    if bounds.empty? || bounds.any? { |b| !b.match?(/\A(?:[<>]=?|=)?\s*\d+(?:\.\d+)*\z/) }
      raise ArgumentError, "Review unsupported advisory range #{range.inspect}"
    end
    Gem::Requirement.new(*bounds).satisfied_by?(Gem::Version.new(version))
  end
end

def matches_advisory?(version, advisory)
  return false if advisory["withdrawn_at"]

  # A repository can also publish advisories for other tools, such as the CodeQL CLI.
  advisory.fetch("vulnerabilities").any? do |item|
    item.fetch("package").fetch("ecosystem") == "actions" &&
      affected?(version, item.fetch("vulnerable_version_range"))
  end
end

def github(path, paginate: false)
  options = paginate ? %w[--paginate --slurp] : []
  data, status = Open3.capture2("gh", "api", "--hostname", "github.com", *options, "--", path)
  abort "Could not check #{path}" unless status.success?
  JSON.parse(data)
end

if $PROGRAM_NAME == __FILE__
  actions = Dir[".github/workflows/*.{yaml,yml}"].flat_map { |path| pins(File.read(path)) }.uniq
  abort "No action pins found" if actions.empty?

  failed = false
  actions.each do |repo, sha, version|
    puts "Checking #{repo} v#{version}"
    commit = github("repos/#{repo}/commits/refs/tags/v#{version}")
    abort "#{repo} v#{version} does not match #{sha}" unless commit.fetch("sha") == sha

    pages = github("repos/#{repo}/security-advisories?state=published&per_page=100", paginate: true)
    pages.flatten.each do |advisory|
      next unless matches_advisory?(version, advisory)

      warn "#{repo} v#{version} matches https://github.com/#{repo}/security/advisories/#{advisory.fetch('ghsa_id')}"
      failed = true
    end
  end
  exit 1 if failed
end
