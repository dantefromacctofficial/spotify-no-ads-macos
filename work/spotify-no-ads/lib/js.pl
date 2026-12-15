#!/usr/bin/perl
# js.pl — tắt gate quảng cáo trong bundle UI của Spotify.
# Dùng: perl js.pl <file.js> [--dry-run]
# Tìm theo nội dung (không theo tên file) nên không phụ thuộc version.
# Exit 0 = đã patch đủ 3 điểm; 1 = không tìm thấy file/điểm patch.
use strict; use warnings;

my $f = shift @ARGV or die "thiếu file\n";
my $dry = (grep { $_ eq '--dry-run' } @ARGV) ? 1 : 0;
my $s;
{ local $/; open my $fh, '<:raw', $f or die "mở $f: $!\n"; $s = <$fh>; close $fh; }
my $orig = $s;
my $n = 0;

# 1. gate: setAdsEnabled luôn ép false
my $c1 = ($s =~ s/(setAdsEnabled:\s*\w\s*=>\s*\{\s*\w+\.adsEnabled\s*=\s*)!0/${1}!1/g);
# 2. state khởi tạo: coi như premium
my $c2 = ($s =~ s/(initialState:\{adsEnabled:)!(\d)(,isPremium:)!(\d)/$1!1$3!0/g);
# 3. setPremium luôn true
my $c3 = ($s =~ s/(setPremium:\s*\([^)]*\)\s*=>\s*\{\s*\w+\.isPremium\s*=\s*)[^;}]+/${1}!0/g);

print "setAdsEnabled->!1 : $c1\ninitialState       : $c2\nsetPremium->!0     : $c3\n";

if (!$dry && defined $s && $s ne $orig) {
    open my $out, '>:raw', $f or die "ghi $f: $!\n";
    print $out $s; close $out;
}
exit(($c1 >= 1 && $c3 >= 1) ? 0 : 1);
