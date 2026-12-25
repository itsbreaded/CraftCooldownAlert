#pragma once
#include "model.h"
#include <yyjson.h>

namespace cca {
struct Json {
    std::unique_ptr<yyjson_doc, decltype(&yyjson_doc_free)> doc;
    explicit Json(string_view s) : doc(yyjson_read(s.data(), s.size(), 0), yyjson_doc_free) {
        if (!doc)
            throw std::runtime_error("Invalid JSON");
    }
    yyjson_val *root() const { return yyjson_doc_get_root(doc.get()); }
};
inline yyjson_val *field(yyjson_val *o, const char *name) { return yyjson_obj_get(o, name); }
inline string_view jsonText(yyjson_val *v) {
    return yyjson_is_str(v) ? string_view(yyjson_get_str(v), yyjson_get_len(v)) : string_view{};
}
} // namespace cca
