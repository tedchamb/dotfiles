use strict;
use warnings;
use Cwd qw(abs_path);
use Fcntl qw(O_CREAT O_EXCL O_RDWR);
use File::Basename qw(dirname);
use File::Compare qw(compare);
use File::Copy qw(copy);

@ARGV == 3 or die "usage: copy-out.pl COPY REL DEST\n";
my ($root, $rel, $dest) = @ARGV;
for ($root, $dest) {
    m{^(?:/|[A-Za-z]:/)} && !/[\r\n]/ or die "expected an absolute path\n";
}
$rel !~ m{(?:^|/)(?:\.{0,2})(?:/|$)|[\\:\r\n]} or die "invalid source path\n";
-d $root && !-l $root or die "invalid review folder\n";
$root = abs_path($root) // die "cannot resolve review folder: $!\n";
my $source = "$root/$rel";
-e $source || -l $source or die "not copied: $rel (missing or inaccessible)\n";
my $real = abs_path($source);
defined $real && $real eq $source && -f $source && (stat _)[3] == 1
    or die "not copied: $rel (linked or not a plain file)\n";

my $folder = abs_path(dirname($dest)) // die "cannot resolve destination folder: $!\n";
my @root = stat $root or die "cannot check review folder: $!\n";
while (1) {
    my @dir = stat $folder or die "cannot check destination folder: $!\n";
    die "destination inside review folder\n" if $dir[0] == $root[0] && $dir[1] == $root[1];
    my $parent = dirname($folder);
    last if $parent eq $folder;
    $folder = $parent;
}

open my $in, '<:raw', $source or die "cannot read $rel: $!\n";
sysopen my $out, $dest, O_RDWR | O_CREAT | O_EXCL, 0600
    or die "cannot create destination $dest: $!\n";
my @created = stat $out;
my $ok = binmode($out) && copy($in, $out) && seek($in, 0, 0) && seek($out, 0, 0)
    && compare($in, $out) == 0;
$ok = 0 unless close $out;
my @now = lstat $dest;
@created && @now && $created[0] == $now[0] && $created[1] == $now[1] && $now[3] == 1
    or die "not copied: destination changed; check $dest and keep the clone\n";
unless ($ok) {
    unlink $dest or die "not copied: unverified partial file at $dest; keep the clone: $!\n";
    die "not copied: $rel (copy or verification failed)\n";
}
print "copied: $rel\n";
