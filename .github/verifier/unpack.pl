# Unpacks a repo's archive, a tar on stdin, into a new and empty folder. The PR's author wrote what is in it.
#
#   gzip -dc <file.tgz> | perl unpack.pl <folder> <bytes>
#
# The one folder that GitHub puts around the code is left out. git keeps no other kind of entry than plain
# files, folders and symlinks, so any other is refused, and so are a path with an empty part, "." or ".." and
# a second entry with the same name.
# While the files are written there is no symlink in the folder, so none can be followed. The symlinks come
# last, when the folder of each is there as a real one. A link that is made never takes the place of
# something, so a folder stays a folder. This also holds on a Mac, where two spellings can be one name.
# Of an entry's mode only one thing counts, as in git: whether its owner may run it.
# <bytes> is the limit for all of it. Each entry counts as 4,096 bytes more than it holds, and each folder
# that is made as 4,096 too, because one path can name hundreds. That also limits how many there can be.
#
# Exit 0, or 1 with a message when the archive is refused. The message quotes nothing from the archive.

use strict;
use warnings;
use Fcntl;

my ($into, $left) = @ARGV;
sub refuse { print STDERR "verify-run: the archive $_[0]\n"; exit 1 }
sub charge { $left -= $_[0]; refuse("holds more than 500 MB") if $left < 0 }
sub take {
  my ($want, $got) = ($_[0], "");
  while (length $got < $want) { read(STDIN, $got, $want - length $got, length $got) or refuse("ends too early") }
  return $got;
}
sub number { $_[0] =~ /^ *([0-7]{1,12})[ \0]*$/ ? oct $1 : refuse("has a number that is none") }

chdir $into or refuse("has no folder to go to");
binmode STDIN;
my (%made, @links, %long);
while ((my $head = take(512)) ne "\0" x 512) {
  my ($name, $mode, $size, $sum, $type, $link, $magic, $before) = unpack "Z100 a8 x16 a12 x12 a8 a1 Z100 a6 x82 Z155", $head;
  substr($head, 148, 8) = " " x 8;
  refuse("has a header that was changed") if number($sum) != unpack "%32C*", $head;
  $size = exists $long{size} && $type !~ /[xg]/ ? $long{size} : number($size);
  charge(4096); charge($size);
  my $padding = -$size % 512;
  if ($type =~ /[xg]/) {
    refuse("has a header that is too long") if $size > 65536;
    my $text = take($size); take($padding);
    next if $type eq "g";   # GitHub puts the commit there
    while ($text =~ s/^([0-9]{1,5}) //) {
      my $pair = substr $text, 0, $1 - length($1) - 1, "";
      my ($key, $value) = $pair =~ /^([^=]+)=([^\0]*)\n\z/ or refuse("has a long header that is none");
      refuse("holds a sparse file") if $key =~ /^GNU\.sparse/;
      refuse("has a size that is none") if $key eq "size" && $value !~ /^[0-9]{1,12}\z/;
      $long{$key} = $value;
    }
    refuse("has a long header that is none") if length $text;
    next;
  }
  $name = "$before/$name" if $magic eq "ustar\0" && length $before;
  $name = $long{path} if exists $long{path};
  $link = $long{linkpath} if exists $long{linkpath};
  %long = ();
  $name =~ s{/\z}{} if $type eq "5";
  my @parts = split m{/}, $name, -1;
  refuse("has a path that leads elsewhere") if !@parts || grep { $_ eq "" || $_ eq "." || $_ eq ".." } @parts;
  shift @parts;
  next if !@parts && $type eq "5";
  refuse("has a file outside its one folder") if !@parts;
  my $path = join "/", @parts;
  pop @parts if $type ne "5";
  for my $n (0 .. $#parts) {
    my $folder = join "/", @parts[0 .. $n];
    next if $made{$folder}++;
    charge(4096);
    mkdir $folder, 0755 or -d $folder or refuse("has a folder that can't be made");
  }
  if ($type eq "0" || $type eq "\0") {
    sysopen my $file, $path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, number($mode) & 0100 ? 0755 : 0644 or refuse("has a file that can't be made");
    for (my $rest = $size; $rest > 0; $rest -= 65536) { print $file take($rest < 65536 ? $rest : 65536) or refuse("can't be written") }
    close $file or refuse("can't be written");
    take($padding);
  }
  elsif ($type eq "2") { refuse("has a link with a size") if $size; push @links, [$link, $path] }
  elsif ($type eq "5") { refuse("has a folder with a size") if $size }
  else { refuse("holds something else than files, folders and symlinks") }
}
symlink $_->[0], $_->[1] or refuse("has a link that can't be made") for @links;
# gzip checks its sum at the end, so the rest has to be read.
while (my $got = read STDIN, my $rest, 65536) { charge($got) }
