package Renderer::Mermaid;
use strict;
use warnings;
use File::Temp;
use POSIX qw(_exit);

sub render {
    my ($source) = @_;
    my $dir = File::Temp->newdir;

    open my $in, '>:raw', "$dir/input.mmd" or die $!;
    print {$in} $source or die $!;
    close $in or die $!;

    my $pid = fork();
    die "Cannot fork: $!" unless defined $pid;

    unless ($pid) {
        open STDERR, '>:raw', "$dir/stderr.log" or _exit(126);

        exec 'timeout', '-k', '2s', '30s',
        ($ENV{MMDC} // 'mmdc'),
        '-q',
        '-i', "$dir/input.mmd",
        '-o', "$dir/output.svg"
            or _exit(127);
    }

    waitpid($pid, 0) == $pid or die "Cannot wait: $!";
    my $status = $?;
    my $exit   = $status >> 8;

    if ($exit == 124) {
        return {
            success => 0,
            error   => 'timeout',
            message => 'Rendering timed out',
        };
    }

    if ($status) {
        my $stderr = '';

        if (open my $err, '<:raw', "$dir/stderr.log") {
            local $/;
            $stderr = <$err> // '';
        }
        # Strip ANSI colour codes
        $stderr =~ s/\x1b\[[0-9;]*m//g;

        if ($stderr =~ /Parse error|Lexical error|UnknownDiagramError/i) {

                my @lines;

                for my $line (split /\R/, $stderr) {
                    next if $line =~ /^\s*$/;
                    last if $line =~ /^\s*Parser\.parseError/;
                    last if $line =~ /^\s*at\s+/;

                    push @lines, $line;
                }

                my $message = join "\n", @lines;

                return {
                    success => 0,
                    error   => 'syntax',
                    message => $message,
                };
            }
            warn "mmdc failed ($status): $stderr";

            return {
                success => 0,
                error   => 'renderer',
                message => 'Rendering failed',
            };
        }

    open my $out, '<:raw', "$dir/output.svg" or die $!;
    local $/;
    my $svg = <$out>;

    unless ($svg && $svg =~ /\A\s*<svg\b/) {
        return {
            success => 0,
            error   => 'renderer',
            message => 'Invalid SVG output',
        };
    }

    return {
        success => 1,
        svg     => $svg,
    };
}

1;
