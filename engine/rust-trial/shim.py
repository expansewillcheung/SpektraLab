"""Point a copy of engine/src/core at the Rust tables: python3 shim.py <copy of core>"""
import sys
from pathlib import Path

core = Path(sys.argv[1])
p = core / 'hanatos.cpp'
s = p.read_text()
b = s.index('bool build_tc_lut(')
s = s[:b] + 'extern "C" void spk_rs_tc_lut(const uint8_t*,size_t,const double*,const double*,const double*,size_t,const double*,double*);\n' + s[b:]
i = s.index('    // Read where it lies', b)
s = s[:i] + '''    if (settings.spectral_gaussian_blur == 0.0 && !settings.apply_hanatos2025_adaptation_surface) {
        uint32_t d[4], nd; const uint8_t* h = blob.half_view("hanatos/spectra_lut", d, nd);
        side = d[0];
        Vec w; if (!tc_lut_weights(colour, blob, film, settings, sensitivity, w, error)) return false;
        Vec sd; if (!standard_illuminant(colour, blob, film.info.reference_illuminant, sd, error)) return false;
        double white[2]; illuminant_to_xy(colour, sd, white);
        Vec locus; spectral_locus_xy(colour, locus);
        out.assign(side * side * 3, 0.0);
        spk_rs_tc_lut(h, side, w.data(), white, locus.data(), locus.size() / 2, compress.active ? compress.knee : nullptr, out.data());
        return true;
    }
''' + s[i:]
p.write_text(s)

p = core / 'cam16.cpp'
s = p.read_text()
s = s.replace('bool cam16_setup_for(', 'struct RsCam{double n,fl,nbb,ncb,z,aw,c,nc,d[3],mi[9],mr[9];};\nextern "C" void spk_rs_cam16_cmax(const RsCam&,const double*,size_t,const double*,size_t,double*);\nbool cam16_setup_for(', 1)
i = s.index('    const double fl_quarter = std::pow(out.F_L, 0.25);')
end = '    parallel_rows(kCmaxNL, row);\n'
j = s.index(end) + len(end)
s = s[:i] + '''    RsCam r{out.n,out.F_L,out.N_bb,out.N_cb,out.z,out.A_w,out.c,out.N_c,{out.D_rgb[0],out.D_rgb[1],out.D_rgb[2]},{},{}};
    std::copy(m16_inverse(), m16_inverse() + 9, r.mi); out.m_to_rgb.to_row_major(r.mr);
    spk_rs_cam16_cmax(r, out.l_grid.data(), kCmaxNL, out.h_grid.data(), kCmaxNH, out.c_max_table.data());
''' + s[j:]
p.write_text(s)
