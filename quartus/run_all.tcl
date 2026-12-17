# =====================================================================
#  run_all.tcl  -  synthesize the 5 square-root architectures in one go
#
#  Usage (from the project root folder, the one that contains src/ and quartus/):
#     quartus_sh -t quartus/run_all.tcl  <teacher.qsf>
#
#  What it does, for each architecture:
#    1. creates a separate Quartus project in syn/<name>/
#    2. copies the teacher's GLOBAL assignments (device, family, settings),
#       like Assignments > Import Assignments > Advanced > Global assignments.
#       Pin locations and the teacher's own source files are NOT copied.
#    3. adds our VHDL files, sets the top level and the 50 MHz constraint
#    4. runs the full compilation (Analysis & Synthesis, Fitter, Assembler, TimeQuest)
#    5. writes the key numbers to syn/results.txt
# =====================================================================

load_package flow

if {[llength $argv] < 1} {
    puts "Usage: quartus_sh -t quartus/run_all.tcl <teacher.qsf>"
    exit 1
}
set root [pwd]
set qsf  [file normalize [lindex $argv 0]]
set sdc  [file normalize [file join $root quartus sqrt_50MHz.sdc]]

# ---------------------------------------------------------------- read the teacher's global assignments
set globals {}
set fh [open $qsf r]
while {[gets $fh line] >= 0} {
    set line [string trim $line]
    if {![string match "set_global_assignment*" $line]} { continue }
    if {![regexp {\-name\s+(\S+)} $line -> aname]} { continue }
    # skip anything tied to the teacher's own project (files, top level, folders, partitions)
    if {[regexp {_FILE$|^TOP_LEVEL_ENTITY$|^PROJECT_OUTPUT_DIRECTORY$|^SEARCH_PATH$|^PARTITION_|^LAST_QUARTUS_VERSION$|^ORIGINAL_QUARTUS_VERSION$|^PROJECT_CREATION_TIME_DATE$} $aname]} { continue }
    lappend globals $line
}
close $fh
puts "Imported [llength $globals] global assignments from $qsf"

# ---------------------------------------------------------------- the 5 designs: name, top-level entity, files
set designs {
    {arch1_newton  sqrt_newton   {src/sqrt_newton.vhd}}
    {arch2_seq     sqrt_seq      {src/sqrt_seq.vhd}}
    {arch3_comb    sqrt_comb_reg {src/sqrt_comb.vhd src/sqrt_comb_reg.vhd}}
    {arch4_pipe    sqrt_pipe     {src/sqrt_pipe.vhd}}
    {arch5_struct  sqrt_struct   {src/struct_blocks.vhd src/struct_control.vhd src/sqrt_struct.vhd}}
}

file mkdir [file join $root syn]
set out [open [file join $root syn results.txt] w]
puts $out "Synthesis results - device from [file tail $qsf]"
puts $out "================================================="

foreach d $designs {
    set name  [lindex $d 0]
    set top   [lindex $d 1]
    set files [lindex $d 2]

    set dir [file join $root syn $name]
    file mkdir $dir
    cd $dir

    project_new $name -overwrite
    foreach g $globals { eval $g }
    set_global_assignment -name TOP_LEVEL_ENTITY $top
    foreach f $files {
        set_global_assignment -name VHDL_FILE [file normalize [file join $root $f]]
    }
    set_global_assignment -name SDC_FILE $sdc
    set_global_assignment -name PROJECT_OUTPUT_DIRECTORY output_files
    export_assignments

    puts "\n=============== Compiling $name (top = $top) ==============="
    if {[catch {execute_flow -compile} err]} {
        puts "*** $name FAILED: $err"
        puts $out "\n### $name : COMPILATION FAILED - open syn/$name/$name.qpf in Quartus to see the messages"
        project_close
        cd $root
        continue
    }
    project_close

    # ------------------------------------------------------------ collect the numbers
    puts $out "\n### $name  (top level: $top)"
    set fit [file join $dir output_files "$name.fit.summary"]
    if {[file exists $fit]} {
        set f [open $fit r]
        while {[gets $f l] >= 0} {
            if {[regexp {Family|Device|Total logic elements|Total registers|Total pins|Embedded Multiplier|Total memory bits} $l]} {
                puts $out "  [string trim $l]"
            }
        }
        close $f
    }
    set sta [file join $dir output_files "$name.sta.rpt"]
    if {[file exists $sta]} {
        set f [open $sta r]
        set in_fmax 0
        set in_setup 0
        while {[gets $f l] >= 0} {
            if {[regexp {^; .*Fmax Summary} $l]}  { set in_fmax 1;  puts $out "  [string trim $l]"; continue }
            if {[regexp {^; .*Setup Summary} $l]} { set in_setup 1; puts $out "  [string trim $l]"; continue }
            if {$in_fmax || $in_setup} {
                if {[string trim $l] eq ""} { set in_fmax 0; set in_setup 0; continue }
                if {[regexp {MHz|clk|Slack} $l]} { puts $out "    [string trim $l]" }
            }
        }
        close $f
    }
    cd $root
}
close $out
puts "\nDone. Results written to syn/results.txt"
