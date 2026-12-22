#include <chrono>
#include <cstdio>
#include <algorithm>
#include <fstream>
#include <functional>
#include <sstream>
#include "blob.hpp"
#include "cam16.hpp"
#include "curves.hpp"
#include "hanatos.hpp"
#include "params.hpp"
#include "printing.hpp"
#include "profile.hpp"
#include "colour.hpp"
#include "minilab.hpp"
#include "spectral.hpp"
#include "digital_intermediate.hpp"
#include "negative_hue.hpp"
using namespace spk; using C=std::chrono::steady_clock;
void t(const char*n,std::function<void()> f,int k=15){std::vector<double>v;for(int i=0;i<k;i++){auto a=C::now();f();v.push_back(std::chrono::duration<double,std::milli>(C::now()-a).count());}std::sort(v.begin(),v.end());printf("%-34s min %8.3f  med %8.3f ms\n",n,v[0],v[k/2]);}
int main(int c,char**a){std::string r=a[1],e;
 t("create: blob open",[&]{Blob b;b.open(r+"/spektralab_constants.bin",e);});
 Blob b;b.open(r+"/spektralab_constants.bin",e);
 t("create: colour init",[&]{Colour q;q.init(b,e);});
 Colour q;q.init(b,e);
 std::ifstream in(r+"/neutral_print_filters.json");std::stringstream ss;ss<<in.rdbuf();std::string s=ss.str();Json f;
 t("create: parse neutral filters",[&]{Json::parse(s,f,e);});
 Params p;
 t("open: init_params (2 profiles)",[&]{init_params(r,"kodak_gold_200","kodak_portra_endura",f,p,e);});
 Vec se;film_sensitivity(q,b,p.film,p.camera,se,e);Vec l;size_t side;
 t("open: build_tc_lut",[&]{if(!build_tc_lut(q,b,p.film,p.settings,p.io.input_gamut_compress,se,l,side,e))puts("X");});
 {std::vector<double>v;t("   of which: read spectra (f16)",[&]{b.get("hanatos/spectra_lut",v,e);});}
 t("open: cam16 baked",[&]{Cam16Setup x;cam16_setup_for(q,"ProPhoto RGB",x,e,r+"/cam16");});
 t("cam16 table computed (4 thr)",[&]{Cam16Setup x;cam16_setup_for(q,"ProPhoto RGB",x,e);},5);
 PrintConstants pc;t("open: print_constants",[&]{print_constants(q,b,p,l,side,pc,e);});
 MinilabCatalog m;m.init(r,e);MinilabTable mt;
 t("open: minilab table (Portra400)",[&]{m.load("kodak_portra_400","kodak_portra_endura","sRGB",mt,e);});
 Mat3 tb;tc_b_matrix(q,b,p.io.input_color_space,p.film.info.reference_illuminant,tb,e);
 Vec il;standard_illuminant(q,b,p.print.info.viewing_illuminant,il,e);const Vec&cm=q.cmfs_1931_2deg();double no=0;for(size_t i=0;i<81;i++)no+=il[i]*cm[3*i+1];
 SpectralConstants sc;prepare_spectral_constants(p.print.data.channel_density,p.print.data.base_density,il,cm,no,sc);
 double xy[2];illuminant_to_xy(q,il,xy);Vec mo;print_curves_morph(p.print.data.log_exposure,p.print.data.model,p.print_render.density_curves_morph,p.print.info.is_positive(),mo,e);
 double g=p.film_render.density_curve_gamma;
 t("open: negative_hue (uncached)",[&]{g+=1e-9;p.film_render.density_curve_gamma=g;sc.channel_density[0]+=1e-12;NegativeHue nh;if(!negative_hue_constants(q,b,p,l,side,tb,sc,xy,mo,nh,e))puts(e.c_str());});
 t("open: di_constants",[&]{DiConstants d;di_constants(q,b,p,l,side,tb,se,d,e);});
}
