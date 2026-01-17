#!/usr/bin/env ruby
require 'rss'
require 'net/http'
require 'uri'
require 'optparse'
require 'fileutils'

options = {
  sleep: 10,
  count: 10
}

OptionParser.new do |opts|
  opts.banner = "Usage: #{$0} <rss_file> [options]"

  opts.on("--sleep SECONDS", Integer, "Sleep between downloads (default: 10)") do |s|
    options[:sleep] = s
  end

  opts.on("-n COUNT", Integer, "Number of episodes to download from oldest (default: 10)") do |n|
    options[:count] = n
  end

  opts.on("--all", "Download all episodes") do
    options[:count] = -1
  end
end.parse!

rss_file = ARGV[0]
unless rss_file
  puts "Error: Please provide an RSS file"
  puts "Usage: #{$0} <rss_file> [options]"
  exit 1
end

def sanitize_filename(name)
  # Remove quotes and characters not allowed in filenames
  # Keep spaces and capitalization
  name.gsub(/["'<>:|?*\\\/]/, '')
      .gsub(/\s+/, ' ')
      .strip
end

def download_file(url, dest_path)
  uri = URI.parse(url)

  Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == 'https') do |http|
    request = Net::HTTP::Get.new(uri)

    http.request(request) do |response|
      case response
      when Net::HTTPRedirection
        return download_file(response['location'], dest_path)
      when Net::HTTPSuccess
        File.open(dest_path, 'wb') do |file|
          response.read_body do |chunk|
            file.write(chunk)
          end
        end
        return true
      else
        puts "  Error: #{response.code} #{response.message}"
        return false
      end
    end
  end
end

# Parse RSS
rss_content = File.read(rss_file)
feed = RSS::Parser.parse(rss_content, false)

podcast_title = sanitize_filename(feed.channel.title)
output_dir = podcast_title

FileUtils.mkdir_p(output_dir)
puts "Downloading to: #{output_dir}/"

# Sort episodes oldest first
episodes = feed.items.sort_by { |item| item.pubDate || Time.at(0) }

# Limit to count (unless -1 for all)
episodes = episodes.first(options[:count]) unless options[:count] == -1

puts "Found #{feed.items.length} episodes, downloading #{episodes.length} (oldest first)"
puts

episodes.each_with_index do |item, index|
  title = item.title || "Episode #{index + 1}"
  enclosure = item.enclosure

  unless enclosure&.url
    puts "Skipping '#{title}' - no audio URL"
    next
  end

  safe_title = sanitize_filename(title)
  ext = File.extname(URI.parse(enclosure.url).path)
  ext = '.mp3' if ext.empty?
  filename = "#{safe_title}#{ext}"
  filepath = File.join(output_dir, filename)

  if File.exist?(filepath)
    puts "[#{index + 1}/#{episodes.length}] Skipping '#{title}' - already exists"
  else
    puts "[#{index + 1}/#{episodes.length}] Downloading: #{title}"

    if download_file(enclosure.url, filepath)
      # Set file modification time to episode publish date
      if item.pubDate
        File.utime(item.pubDate, item.pubDate, filepath)
        # On macOS, also set creation date
        if RUBY_PLATFORM =~ /darwin/
          formatted = item.pubDate.strftime('%m/%d/%Y %H:%M:%S')
          system('SetFile', '-d', formatted, filepath, err: File::NULL)
        end
      end
      puts "  Saved: #{filename}"

      # Sleep between downloads (only after actual downloads)
      if index < episodes.length - 1 && options[:sleep] > 0
        sleep(options[:sleep])
      end
    end
  end
end

puts
puts "Done!"
