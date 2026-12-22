// every heavy setup product, for 4 films, to a file
#include <cstdio>
#include <algorithm>
#include <cstdlib>
#include <string>
#include <vector>
#include <fstream>
#include <sstream>
#include "cam16.hpp"
#include "curves.hpp"
#include "hanatos.hpp"
#include "spectral.hpp"
#include "digital_intermediate.hpp"
#include "negative_hue.hpp"
#include "profile.hpp"
#include <filesystem>
using namespace spk;
int main(int c,char**a){std::string r=a[1],e;FILE*o=fopen(a[2],"wb");int lim=c>3?atoi(a[3]):1000;auto w=[&](const double*p,size_t n){fwrite(p,8,n,o);};auto v=[&](const Vec&x){w(x.data(),x.size());};
 Blob b;b.open(r+"/spektralab_constants.bin",e);Colour q;q.init(b,e);for(auto&n:b.names()){Vec x;b.get(n,x,e);v(x);}
 for(const char*s:{"sRGB","Display P3","ProPhoto RGB"}){Cam16Setup x;cam16_setup_for(q,s,x,e);v(x.c_max_table);}
 std::ifstream in(r+"/neutral_print_filters.json");std::stringstream ss;ss<<in.rdbuf();Json f;Json::parse(ss.str(),f,e);
 std::vector<std::string> st;for(auto&d:std::filesystem::directory_iterator(r+"/profiles"))if(d.path().extension()==".json")st.push_back(d.path().stem());std::sort(st.begin(),st.end());int n=0,nh_n=0;
 for(auto&s:st){Profile pr;std::string ee;if(!load_profile(r,s,pr,ee)||pr.info.stage!="filming")continue;if(n>=lim)break;Params p;if(!init_params(r,s,"kodak_portra_endura",f,p,e)){printf("skip %s %s\n",s.c_str(),e.c_str());continue;}n++;
 for(double blur:{0.0,2.0}){if(blur&&n%8)continue;p.settings.spectral_gaussian_blur=blur;
 Vec se,l;size_t side;film_sensitivity(q,b,p.film,p.camera,se,e);if(!build_tc_lut(q,b,p.film,p.settings,p.io.input_gamut_compress,se,l,side,e)){puts(e.c_str());continue;}v(l);
 Mat3 tb;tc_b_matrix(q,b,p.io.input_color_space,p.film.info.reference_illuminant,tb,e);
 if(p.film.info.is_positive())continue;
 Vec il;standard_illuminant(q,b,p.print.info.viewing_illuminant,il,e);const Vec&cm=q.cmfs_1931_2deg();double no=0;for(size_t i=0;i<81;i++)no+=il[i]*cm[3*i+1];SpectralConstants sc;prepare_spectral_constants(p.print.data.channel_density,p.print.data.base_density,il,cm,no,sc);double xy[2];illuminant_to_xy(q,il,xy);Vec mo;print_curves_morph(p.print.data.log_exposure,p.print.data.model,p.print_render.density_curves_morph,false,mo,e);
 sc.channel_density[0]+=1e-12*n;NegativeHue h;if(negative_hue_constants(q,b,p,l,side,tb,sc,xy,mo,h,e)){v(h.map);v(h.layers);v(h.gamut);nh_n++;}
 DiConstants d;if(di_constants(q,b,p,l,side,tb,se,d,e)){v(d.curve.x);v(d.curve.y);w(d.matrix,9);}}}
 fclose(o);printf("%d films, %d hue maps\n",n,nh_n);}
