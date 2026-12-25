#pragma once
#include "model.h"
namespace cca {
struct Candidate {
    string version, digest;
};
Candidate newest(string_view json, string_view current, bool &more);
bool verify(string_view version, string_view bytes, string_view sig, string_view digest = {});
string checkUpdate();
Market fetchMarket(House house);
wstring arguments(const wstring &root, bool hidden);
void install(const wstring &exe, string_view bytes, const wstring &args);
bool acknowledge();
} // namespace cca
