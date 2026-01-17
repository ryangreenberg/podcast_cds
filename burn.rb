#!/usr/bin/env ruby
require 'optparse'
require 'fileutils'
require 'tmpdir'

CD_CAPACITY = 700 * 1024 * 1024 # 700MB in bytes

options = {
  start: 1,
  skip: nil,
  cd_title: nil
}

OptionParser.new do |opts|
  opts.banner = "Usage: #{$0} <directory> [options]"

  opts.on("--start START", "Start from index (1-indexed) or filename") do |s|
    options[:start] = s
  end

  opts.on("--skip PATTERN", "Skip files containing PATTERN (case-insensitive), but preserve numbering") do |s|
    options[:skip] = s.downcase
  end

  opts.on("--cd-title TITLE", "Custom CD volume name (default: '[Podcast] YYYY-MM to YYYY-MM')") do |t|
    options[:cd_title] = t
  end
end.parse!

directory = ARGV[0]
unless directory && Dir.exist?(directory)
  puts "Error: Please provide a valid directory"
  puts "Usage: #{$0} <directory> [--start INDEX_OR_FILENAME] [--skip PATTERN]"
  exit 1
end

# Get all mp3 files sorted by creation/modification time
files = Dir.glob(File.join(directory, "*.mp3")).sort_by { |f| File.mtime(f) }

if files.empty?
  puts "No MP3 files found in #{directory}"
  exit 1
end

puts "Found #{files.length} MP3 files in #{directory}"

# Determine start index
start_index = 0
if options[:start].is_a?(String) && options[:start] =~ /^\d+$/
  start_index = options[:start].to_i - 1 # Convert to 0-indexed
elsif options[:start].is_a?(String)
  # It's a filename, find it
  found = files.find_index { |f| File.basename(f) == options[:start] }
  if found
    start_index = found
  else
    puts "Error: File '#{options[:start]}' not found in directory"
    exit 1
  end
else
  start_index = options[:start].to_i - 1
end

if start_index < 0 || start_index >= files.length
  puts "Error: Start index out of range (1-#{files.length})"
  exit 1
end

puts "Starting from: #{File.basename(files[start_index])} (#{start_index + 1}/#{files.length})"
puts

# Select files that fit on CD
# Store [file, original_index] to preserve numbering when skipping
selected_files = []
total_size = 0
last_index = start_index

files[start_index..].each_with_index do |file, idx|
  original_index = start_index + idx
  size = File.size(file)

  # Check if we should skip this file
  if options[:skip] && File.basename(file).downcase.include?(options[:skip])
    last_index = original_index + 1
    next
  end

  break if total_size + size > CD_CAPACITY

  selected_files << [file, original_index]
  total_size += size
  last_index = original_index + 1
end

if selected_files.empty?
  puts "Error: No files to burn (first file exceeds CD capacity or all files skipped)"
  exit 1
end

skipped = last_index - start_index - selected_files.length
skip_msg = skipped > 0 ? " (#{skipped} skipped)" : ""
puts "Selected #{selected_files.length} files#{skip_msg} (#{(total_size / 1024.0 / 1024.0).round(1)} MB)"
puts

# Generate CD title from podcast name and date range
podcast_name = File.basename(directory)
first_date = File.mtime(selected_files.first[0])
last_date = File.mtime(selected_files.last[0])

cd_title = options[:cd_title] || "#{podcast_name} #{first_date.strftime('%Y-%m')} to #{last_date.strftime('%Y-%m')}"
puts "CD Title: #{cd_title}"
puts

# Create temp directory for staging
staging_dir = Dir.mktmpdir("cd_burn_")

begin
  # Copy files with numbered prefixes (using original index for numbering)
  selected_files.each do |file, original_index|
    prefix = format("%03d", original_index + 1)
    new_name = "#{prefix}_#{File.basename(file)}"
    dest = File.join(staging_dir, new_name)

    puts "  #{new_name}"
    FileUtils.cp(file, dest)
    # Preserve the original modification time
    File.utime(File.mtime(file), File.mtime(file), dest)
  end

  puts
  puts "Creating ISO..."

  iso_name = "podcast_cd_#{start_index + 1}.iso"
  system("hdiutil", "makehybrid", "-iso", "-joliet", "-volname", cd_title, "-o", iso_name, staging_dir)

  unless File.exist?(iso_name)
    puts "Error: Failed to create ISO"
    exit 1
  end

  puts
  puts "Created: #{iso_name}"
  puts

  # Show what would be next
  if last_index < files.length
    skip_flag = options[:skip] ? " --skip '#{options[:skip]}'" : ""
    puts "Next disc: ruby #{$0} '#{directory}' --start #{last_index + 1}#{skip_flag}"
    puts "  Starting with: #{File.basename(files[last_index])}"
  else
    puts "All files fit on this disc!"
  end

  puts
  print "Burn #{iso_name} now? [y/N] "
  answer = STDIN.gets.chomp.downcase

  if answer == 'y'
    puts "Burning..."
    system("hdiutil", "burn", iso_name,
           "-underrun",      # buffer underrun protection
           "-forceclose",    # finalize disc for universal compatibility
           "-verifyburn")    # verify after burning (default, but explicit)
  else
    puts "ISO saved. Burn later with: hdiutil burn #{iso_name} -underrun -forceclose -verifyburn"
  end

ensure
  # Clean up staging directory
  FileUtils.rm_rf(staging_dir)
end
