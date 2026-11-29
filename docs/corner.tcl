# =====================================================================
#  corner2.tcl : PCORNER ring with the 45-degree bend pushed toward
#                the corner by D um, plus VIA1/VIA2 fill.
#
#  Load once :  tsource ./scripts/corner2.tcl
#  Then      :  tsk_corner D          preview only (vertices + via count)
#               tsk_corner D via      draw VIA1, VIA2 only
#               tsk_corner D metal    draw MET1-3 polygons only
#               tsk_corner D all      draw metal and vias
#  D = 0 gives the current shape. Max D = 69.6
# =====================================================================

set VIA_SIZE   0.8
set VIA_SPACE  2.4
set ENC        1.0
set GRID       0.01
set STAGGER    1
set V1_LAYER   "VIA1"
set V2_LAYER   "VIA2"
set MET_LAYERS {MET1 MET2 MET3}
set EPS        1e-6

proc snap {v} {
    return [format "%.3f" [expr {round($v / $::GRID) * $::GRID}]]
}

# ---------- ring shapes (current PCORNER values, bend moved by d) ----------
proc corner_rings {d} {
    set r1 [list 251.5 0  [expr {87.6-$d}] 0  0 [expr {87.6-$d}]  0 251.5 \
                 29.6 251.5  29.6 [expr {99.93-$d}]  [expr {99.93-$d}] 29.6  251.5 29.6]
    set r2 [list 251.5 48.39  [expr {135.25-$d}] 48.39  48.39 [expr {135.25-$d}]  48.39 251.5 \
                 78 251.5  78 [expr {147.6-$d}]  [expr {147.6-$d}] 78  251.5 78]
    set out {}
    foreach r [list $r1 $r2] {
        set s {}
        foreach v $r { lappend s [snap $v] }
        lappend out $s
    }
    return $out
}

# ---------- point in polygon ----------
proc pip {px py pts} {
    set n [expr {[llength $pts] / 2}]
    set inside 0
    set j [expr {$n - 1}]
    for {set i 0} {$i < $n} {incr i} {
        set xi [lindex $pts [expr {2*$i}]];   set yi [lindex $pts [expr {2*$i+1}]]
        set xj [lindex $pts [expr {2*$j}]];   set yj [lindex $pts [expr {2*$j+1}]]
        if {(($yi > $py) != ($yj > $py)) &&
            ($px < ($xj - $xi) * ($py - $yi) / double($yj - $yi) + $xi)} {
            set inside [expr {!$inside}]
        }
        set j $i
    }
    return $inside
}

proc rect_inside {x1 y1 x2 y2 pts} {
    set e $::EPS
    foreach {cx cy} [list [expr {$x1+$e}] [expr {$y1+$e}] [expr {$x2-$e}] [expr {$y1+$e}] \
                          [expr {$x2-$e}] [expr {$y2-$e}] [expr {$x1+$e}] [expr {$y2-$e}]] {
        if {![pip $cx $cy $pts]} { return 0 }
    }
    foreach {vx vy} $pts {
        if {$vx > $x1 + $e && $vx < $x2 - $e && $vy > $y1 + $e && $vy < $y2 - $e} { return 0 }
    }
    return 1
}

proc fill_poly {pts layer offset draw} {
    set s $::VIA_SIZE;  set enc $::ENC
    set pitch [expr {$::VIA_SIZE + $::VIA_SPACE}]
    set xs {}; set ys {}
    foreach {x y} $pts { lappend xs $x; lappend ys $y }
    set minx [tcl::mathfunc::min {*}$xs];  set maxx [tcl::mathfunc::max {*}$xs]
    set miny [tcl::mathfunc::min {*}$ys];  set maxy [tcl::mathfunc::max {*}$ys]
    set count 0
    for {set y [expr {$miny + $enc + $offset}]} {$y + $s + $enc <= $maxy + $::EPS} {set y [expr {$y + $pitch}]} {
        for {set x [expr {$minx + $enc + $offset}]} {$x + $s + $enc <= $maxx + $::EPS} {set x [expr {$x + $pitch}]} {
            if {[rect_inside [expr {$x-$enc}] [expr {$y-$enc}] [expr {$x+$s+$enc}] [expr {$y+$s+$enc}] $pts]} {
                if {$draw} {
                    set cv [dbs get topCellView]
                    dbs create rect -design $cv -lpp [list $layer drawing] \
                        -box [list [list [snap $x] [snap $y]] [list [snap [expr {$x+$s}]] [snap [expr {$y+$s}]]]]
                }
                incr count
            }
        }
    }
    return $count
}

# ---------- metal polygon (syntax not yet confirmed in this L-Edit) ----------
proc make_poly {layer pts} {
    set cv [dbs get topCellView]
    set pl {}
    foreach {x y} $pts { lappend pl [list $x $y] }
    dbs create polygon -design $cv -lpp [list $layer drawing] -points $pl
}

proc tsk_corner {d {mode preview}} {
    if {$d < 0 || $d > 69.6} { puts "ERROR: D must be 0 ~ 69.6"; return }
    set rings [corner_rings $d]

    set k 1
    foreach r $rings {
        puts "--- ring $k vertices (#: X Y) ---"
        set i 1
        foreach {x y} $r { puts "  $i: $x $y"; incr i }
        incr k
    }

    if {$mode eq "metal" || $mode eq "all"} {
        foreach L $::MET_LAYERS {
            foreach r $rings {
                if {[catch {make_poly $L $r} err]} {
                    puts "METAL FAILED ($L): $err"
                    puts "-> edit the vertices by hand with the table above"
                    return
                }
            }
        }
        puts "METAL DONE: $::MET_LAYERS"
    }

    set dv [expr {$mode eq "via" || $mode eq "all"}]
    set off2 [expr {$::STAGGER ? ($::VIA_SIZE + $::VIA_SPACE) / 2.0 : 0.0}]
    set n1 0; set n2 0
    foreach r $rings {
        incr n1 [fill_poly $r $::V1_LAYER 0.0 $dv]
        incr n2 [fill_poly $r $::V2_LAYER $off2 $dv]
    }
    if {$dv} { set w "DRAWN" } else { set w "PREVIEW" }
    puts "$w (D=$d): $::V1_LAYER $n1 , $::V2_LAYER $n2"
}
