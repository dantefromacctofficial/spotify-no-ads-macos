#!/usr/bin/perl
# engine.pl — patch binary theo bảng pattern, có profile.
#
#   perl engine.pl --bin <path> --table <tsv> --version 1.3.13.2972 \
#                  --os macOS --arch arm64 [--profile stealth|hard] [--dry-run] [--quiet]
#
# TSV: name <TAB> pattern <TAB> replacement <TAB> minver <TAB> maxver <TAB>
#      os <TAB> arch <TAB> require <TAB> profile
#   profile: any (mặc định) | stealth | hard
#
# Exit 0 = mọi patch require đều áp dụng. 1 = có patch require trượt. 2 = lỗi tham số/file.
use strict; use warnings;

my %a;
while (@ARGV) { my $k = shift @ARGV; my $v = shift @ARGV; $a{$k} = $v; }
my $bin     = $a{'--bin'}     or die "thiếu --bin\n";
my $tab     = $a{'--table'}   or die "thiếu --table\n";
my $ver     = $a{'--version'} or die "thiếu --version\n";
my $os      = $a{'--os'}      // 'macOS';
my $arch    = $a{'--arch'}    // 'arm64';
my $profile = $a{'--profile'} // 'any';
my $dry     = exists $a{'--dry-run'};
my $quiet   = exists $a{'--quiet'};

sub vcmp {
    my ($x, $y) = @_;
    my @x = split /\./, $x; my @y = split /\./, $y;
    for my $i (0 .. 3) {
        my ($p, $q) = ($x[$i] // 0, $y[$i] // 0);
        return $p <=> $q if $p != $q;
    }
    0;
}

my $data;
{ local $/; open my $fh, '<:raw', $bin or die "mở $bin: $!\n"; $data = <$fh>; close $fh; }
my $orig = $data;

open my $tf, '<', $tab or die "mở $tab: $!\n";
my (@applied, @skipped, @missed, @filtered);
while (my $line = <$tf>) {
    chomp $line;
    next if $line =~ /^\s*(#|$)/;
    my ($name, $pat, $rep, $minv, $maxv, $pos, $par, $req, $prof) = split /\t/, $line;
    next unless defined $req;
    $pos  = 'any' unless defined $pos  && length $pos;
    $par  = 'any' unless defined $par  && length $par;
    $prof = 'any' unless defined $prof && length $prof;
    $minv = '0'   unless defined $minv && length $minv;
    $maxv = '9999' unless defined $maxv && length $maxv;

    # lọc theo môi trường
    next if $pos ne 'any' && $pos ne $os;
    next if $par ne 'any' && $par ne $arch;
    if ($prof ne 'any' && $profile ne 'any' && $prof ne $profile) { push @filtered, $name; next; }
    if (vcmp($ver, $minv) < 0 || vcmp($ver, $maxv) > 0) { push @skipped, $name; next; }

    my $q = eval { qr/$pat/ };
    if ($@) { push @missed, "$name (regex lỗi: $@)"; next; }

    (my $r = $rep) =~ s/\\x([0-9A-Fa-f]{2})/chr(hex($1))/ge;
    (my $r2 = $r) =~ s/\\([0-9]{1,3})/chr($1)/ge;   # \0NN octal

    my @off;
    { my $probe = $orig; while ($probe =~ /$q/g) { push @off, $-[0]; } }

    if (@off) {
        $data =~ s/$q/$r2/g;
        push @applied, [$name, scalar(@off), \@off];
    } else {
        if ($req eq '1') { push @missed, $name } else { push @skipped, $name }
    }
}
close $tf;

unless ($quiet) {
    printf "%-22s %-6s %-10s %s\n", 'PATCH', 'SITES', 'BYTES', 'FIRST OFFSET';
    for my $p (@applied) {
        my ($n, $c, $o) = @$p;
        my $bytes = $c * 4;
        printf "%-22s %-6d %-10d %s\n", $n, $c, $bytes, $o->[0];
    }
    printf "%-22s %-6d\n", 'TOTAL', scalar @applied;
    print  "bỏ qua (profile): @filtered\n" if @filtered && $profile ne 'any';
    print  "bỏ qua (version/os/arch): @skipped\n" if @skipped;
}

if (!$dry && $data ne $orig) {
    open my $out, '>:raw', $bin or die "ghi $bin: $!\n";
    print $out $data; close $out;
}

if (@missed) {
    warn "TRƯỢT (require): @missed\n";
    exit 1;
}
exit 0;
