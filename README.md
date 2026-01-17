# Podcast CD Burner

Tools for downloading podcast episodes and burning them to MP3 CDs.

## download.rb

Downloads podcast episodes from an RSS feed, starting from the oldest episodes.

```bash
ruby download.rb <rss_file> [options]
```

Options:
- `-n COUNT` Number of episodes to download (default: 10)
- `--all` Download all episodes
- `--sleep SECONDS` Delay between downloads (default: 10)

Examples:

```bash
ruby download.rb my_podcast.rss -n 50
ruby download.rb my_podcast.rss --all --sleep 5
```

Files are saved to a directory named after the podcast, with filenames sanitized and modification dates set to the original episode publish date.

## burn.rb

Creates an ISO from podcast files and burns to CD-R. Automatically calculates how many episodes fit on a 700MB disc and numbers files for playback order. Uses `hdiutil` so only for MacOS.

```bash
ruby burn.rb <directory> [options]
```

Options:
- `--start START` Start from index (1-indexed) or filename
- `--skip PATTERN` Skip files containing pattern (case-insensitive), preserving numbering gaps

Examples:

```bash
ruby burn.rb "My Podcast/"
ruby burn.rb "My Podcast/" --skip repeat
ruby burn.rb "My Podcast/" --start 36
```

The script will:
1. Select files that fit on a CD-R (up to 700MB)
2. Prefix filenames with 3-digit numbers (001_, 002_, etc.) for playback order
3. Create an ISO image using `hidutil`
4. Prompt to burn immediately or save for later
5. Show the command needed for the next disc

## Workflow

1. Download episodes:

```bash
ruby download.rb podcast.rss --all --sleep 10
```

2. Burn first disc:

```bash
ruby burn.rb "Podcast Name/" --skip encore
```

3. Insert next blank CD-R and run the command shown for the next disc.

4. Repeat.
