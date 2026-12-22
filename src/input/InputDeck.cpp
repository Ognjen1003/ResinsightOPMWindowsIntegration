// SPDX-License-Identifier: GPL-3.0-or-later

#include "InputDeck.h"
#include "CorefloodDeck.h"

#include <QDate>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QHash>
#include <QJsonArray>
#include <QJsonDocument>
#include <QRegularExpression>
#include <QSaveFile>
#include <QSet>

#include <cmath>
#include <limits>
#include <stdexcept>

namespace
{
QString resource(const QString& path)
{
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) throw std::runtime_error("Missing Input resource");
    return QString::fromUtf8(file.readAll());
}

void require(bool condition, const QString& message)
{
    if (!condition) throw std::runtime_error(message.toStdString());
}

QStringList words(const QString& text)
{
    return text.split(QRegularExpression("\\s+"), Qt::SkipEmptyParts);
}

bool truthy(const QJsonValue& value)
{
    if (value.isArray()) return !value.toArray().isEmpty();
    if (value.isBool()) return value.toBool();
    return !Input::valueText(value).isEmpty();
}

bool condition(const QString& expression, const QJsonObject& values)
{
    const auto parts = expression.split("==");
    if (parts.size() == 1) return truthy(values.value(expression.trimmed()));
    require(parts.size() == 2, "Unsupported template condition");
    return Input::valueText(values.value(parts[0].trimmed())) == parts[1].trimmed();
}

double number(const QString& raw)
{
    bool ok = false;
    QString normalized = raw;
    normalized.replace('D', 'E', Qt::CaseInsensitive);
    const double result = normalized.toDouble(&ok);
    require(ok && std::isfinite(result), "Expected a finite number");
    return result;
}

void bounds(const QJsonObject& spec, double value)
{
    if (spec.contains("min")) require(value >= spec["min"].toDouble(), "Below minimum " + Input::valueText(spec["min"]));
    if (spec.contains("max")) require(value <= spec["max"].toDouble(), "Above maximum " + Input::valueText(spec["max"]));
}

QString scalar(const QJsonObject& spec, const QString& raw, bool cell)
{
    const QString type = spec["type"].toString();
    if (raw.isEmpty() || (cell && raw == "1*"))
    {
        require(spec["optional"].toBool(), "Required value is empty");
        return "1*";
    }
    if (type == "int")
    {
        bool ok = false;
        const auto v = raw.toLongLong(&ok);
        require(ok, "Expected an integer");
        bounds(spec, static_cast<double>(v));
        return QString::number(v);
    }
    if (type == "number")
    {
        bounds(spec, number(raw));
        return raw;
    }
    if (type == "enum")
    {
        for (const auto& option : spec["options"].toArray())
        {
            const QString value = option.isObject() ? option.toObject()["value"].toString() : option.toString();
            if (value.compare(raw, Qt::CaseInsensitive) == 0)
                return spec["quote"].toBool(cell) ? "'" + value + "'" : value;
        }
        throw std::runtime_error("Choose a supported option");
    }
    if (type == "text")
    {
        const QRegularExpression allowed(cell ? "^[A-Za-z0-9_.-]+$" : "^[A-Za-z0-9_. -]+$");
        require(allowed.match(raw).hasMatch(), "Unsupported characters");
        if (cell && spec["max8"].toBool(true)) require(raw.size() <= 8, "Maximum eight characters");
        return spec["quote"].toBool(cell) ? "'" + raw + "'" : raw;
    }
    throw std::runtime_error("Unsupported field type");
}

qint64 countExpression(const QString& expression, const QJsonObject& values)
{
    qint64 count = 1;
    for (const auto& part : expression.split('*'))
    {
        bool ok = false;
        const QString source = values.contains(part) ? Input::valueText(values[part]) : part;
        const qint64 factor = source.toLongLong(&ok);
        require(ok && factor > 0 && count <= std::numeric_limits<qint64>::max() / factor, "Invalid grid dimensions");
        count *= factor;
    }
    return count;
}

QString numberList(const QJsonObject& spec, const QString& raw, const QJsonObject& values)
{
    const auto tokens = words(raw);
    require(!tokens.isEmpty(), "Required value list is empty");
    qint64 count = 0;
    for (const auto& token : tokens)
    {
        const auto parts = token.split('*');
        require(parts.size() <= 2, "Use a number or N*value");
        qint64 repeat = 1;
        if (parts.size() == 2)
        {
            bool ok = false;
            repeat = parts[0].toLongLong(&ok);
            require(ok && repeat > 0, "Invalid positive repeat count");
        }
        const double value = number(parts.last());
        const QString key = spec["key"].toString();
        if (key == "PORO") require(value >= 0 && value <= 1, "Porosity must be within 0..1");
        if (key.startsWith("PERM")) require(value >= 0, "Permeability cannot be negative");
        if (key == "DX" || key == "DY" || key == "DZ" || key == "TSTEP" || key == "DENSITY")
            require(value > 0, "Values must be positive");
        require(count <= std::numeric_limits<qint64>::max() - repeat, "Value count is too large");
        count += repeat;
    }
    const auto counts = spec["count"].toArray();
    if (!counts.isEmpty())
    {
        QStringList expected;
        for (const auto& expression : counts)
            expected << QString::number(countExpression(Input::valueText(expression), values));
        require(expected.contains(QString::number(count)), QString("Got %1 values, expected %2").arg(count).arg(expected.join(" or ")));
    }
    return tokens.join(' ');
}

using Rows = QList<QJsonObject>;

Rows readRows(const QJsonObject& field, const QJsonValue& raw)
{
    Rows rows;
    const auto columns = field["columns"].toArray();
    for (const auto& row : raw.toArray())
    {
        QJsonObject result;
        for (qsizetype i = 0; i < columns.size(); ++i)
        {
            const QString key = columns[i].toObject()["key"].toString();
            const auto v = row.isObject() ? row.toObject().value(key) : row.toArray().at(i);
            result.insert(key, Input::valueText(v));
        }
        bool nonempty = false;
        for (const auto& v : result) nonempty |= !v.toString().isEmpty();
        if (nonempty) rows.append(result);
    }
    return rows;
}

QString renderTable(const QJsonObject& field, const Rows& rows, QStringList& errors)
{
    const QString key = field["key"].toString();
    const auto columns = field["columns"].toArray();
    const QString record = field["record_by"].toString();
    const QString suffix = field["row_suffix"].toString();
    const int minRows = field["min_rows"].toInt();
    const int maxRows = field["max_rows"].toInt(std::numeric_limits<int>::max());
    if (rows.size() < minRows || rows.size() > maxRows)
        errors << QString("%1: expected %2 to %3 rows").arg(key).arg(minRows).arg(maxRows);

    QStringList lines;
    QHash<QString, double> previous;
    QHash<QString, QSet<QString>> seen;
    const QString inner = record.isEmpty() ? QString() : columns[1].toObject()["key"].toString();
    for (qsizetype r = 0; r < rows.size(); ++r)
    {
        const auto& row = rows[r];
        QJsonObject rendered;
        QStringList cells;
        const bool continuation = !record.isEmpty() && row.value(record).toString().isEmpty();
        if (!continuation && !inner.isEmpty()) previous.remove(inner);
        if (continuation && r == 0) errors << key + ": first row must start a record";
        for (const auto& colValue : columns)
        {
            const auto col = colValue.toObject();
            const QString column = col["key"].toString();
            QString raw = row.value(column).toString();
            if (raw.isEmpty()) raw = Input::valueText(col["default"]);
            try
            {
                const QString value = continuation && column == record ? QString() : scalar(col, raw, true);
                rendered.insert(column, value);
                cells << value;
                if (value.isEmpty() || value == "1*") continue;
                if (field["increasing"].toArray().contains(column) || column == inner)
                {
                    const double v = number(raw);
                    require(!previous.contains(column) || v > previous[column], "Must be strictly increasing");
                    previous[column] = v;
                }
                if (field["unique"].toArray().contains(column))
                {
                    const QString name = raw.toUpper();
                    require(!seen[column].contains(name), "Duplicate value");
                    seen[column].insert(name);
                }
            }
            catch (const std::exception& e)
            {
                errors << QString("%1 row %2, %3: %4").arg(key).arg(r + 1).arg(column, QString::fromUtf8(e.what()));
            }
        }
        const auto modeRequires = field["mode_requires"].toObject();
        const QString mode = row.value(modeRequires["column"].toString()).toString().toUpper();
        const QString needed = modeRequires["map"].toObject()[mode].toString();
        if (!needed.isEmpty() && (rendered[needed].toString().isEmpty() || rendered[needed].toString() == "1*"))
            errors << QString("%1 row %2: %3 needs %4").arg(key).arg(r + 1).arg(mode, needed);

        QString line = field["row_template"].toString();
        if (line.isEmpty()) line = cells.join(' ').simplified();
        else for (auto it = rendered.begin(); it != rendered.end(); ++it) line.replace("{" + it.key() + "}", it.value().toString());
        if (!suffix.isEmpty() && (record.isEmpty() || r + 1 == rows.size() || !rows[r + 1].value(record).toString().isEmpty()))
            line += " " + suffix;
        lines << (" " + line);
    }
    return lines.join('\n');
}

void validateRelations(const QJsonArray& fields, const QHash<QString, Rows>& tables, const QJsonObject& values, QStringList& errors)
{
    for (const auto& item : fields)
    {
        const auto field = item.toObject();
        const auto key = field["key"].toString();
        for (const auto& refValue : field["references"].toArray())
        {
            const auto ref = refValue.toObject();
            QSet<QString> target;
            for (const auto& row : tables.value(ref["table"].toString()))
                target.insert(row.value(ref["table_column"].toString()).toString().toUpper());
            const auto rows = tables.value(key);
            for (qsizetype r = 0; r < rows.size(); ++r)
            {
                const auto well = rows[r].value(ref["column"].toString()).toString();
                if (!target.contains(well.toUpper())) errors << QString("%1 row %2: unknown well %3").arg(key).arg(r + 1).arg(well);
            }
        }
    }

    for (const QString key : {"WELLS", "COMPDAT"})
    {
        const auto rows = tables.value(key);
        for (qsizetype r = 0; r < rows.size(); ++r)
        {
            const auto& row = rows[r];
            const QHash<QString, QString> dimensions{{"i", "NX"}, {"j", "NY"}, {"k1", "NZ"}, {"k2", "NZ"}};
            for (auto it = dimensions.begin(); it != dimensions.end(); ++it)
            {
                const auto v = row.value(it.key()).toString();
                if (!v.isEmpty() && v != "1*" && v.toInt() > Input::valueText(values[it.value()]).toInt())
                    errors << QString("%1 row %2: %3 exceeds %4").arg(key).arg(r + 1).arg(it.key(), it.value());
            }
            if (key == "COMPDAT" && row["k1"].toString().toInt() > row["k2"].toString().toInt())
                errors << QString("COMPDAT row %1: K1 must be <= K2").arg(r + 1);
        }
    }
    const QStringList months{"JAN","FEB","MAR","APR","MAY","JUN","JUL","AUG","SEP","OCT","NOV","DEC"};
    auto asDate = [&months](const QString& d, const QString& m, const QString& y)
    {
        return QDate(y.toInt(), months.indexOf(m.toUpper()) + 1, d.toInt());
    };
    QDate previous = asDate(Input::valueText(values["START_DAY"]), Input::valueText(values["START_MONTH"]), Input::valueText(values["START_YEAR"]));
    if (!previous.isValid()) errors << "RUNSPEC: invalid start date";
    const auto dates = tables.value("DATES");
    for (qsizetype r = 0; r < dates.size(); ++r)
    {
        const auto& row = dates[r];
        const QDate date = asDate(row["day"].toString(), row["month"].toString(), row["year"].toString());
        if (!date.isValid() || date <= previous) errors << QString("DATES row %1: use a valid later date").arg(r + 1);
        previous = date;
    }
}

QString renderTemplate(QString text, const QJsonObject& values, const QHash<QString, QString>& substitutions)
{
    const QRegularExpression block(R"(\{\{#if\s+([^}]+)\}\}((?:(?!\{\{#if).)*?)\{\{/if\}\})",
                                   QRegularExpression::DotMatchesEverythingOption);
    for (auto match = block.match(text); match.hasMatch(); match = block.match(text))
    {
        const QStringList branches = match.captured(2).split("{{else}}");
        require(branches.size() <= 2, "Invalid template branches");
        const QString selected = condition(match.captured(1), values) ? branches.first() : branches.value(1);
        text.replace(match.capturedStart(), match.capturedLength(), selected);
    }
    const QRegularExpression token(R"(\{\{([A-Z_0-9]+(?:#rows)?)\}\})");
    for (auto match = token.match(text); match.hasMatch(); match = token.match(text))
    {
        require(substitutions.contains(match.captured(1)), "Missing template placeholder " + match.captured(1));
        text.replace(match.capturedStart(), match.capturedLength(), substitutions[match.captured(1)]);
    }
    require(!text.contains("{{"), "Unresolved template directive");
    return text;
}
}

QJsonObject Input::manifest(ModelTemplate model)
{
    const QString path = model == ModelTemplate::Coreflood ? ":/opm-input/Coreflood.form.json" : ":/opm-input/BlackOil.form.json";
    return QJsonDocument::fromJson(resource(path).toUtf8()).object();
}

QString Input::valueText(const QJsonValue& value)
{
    return value.toVariant().toString().trimmed();
}

QJsonObject Input::defaults(const QJsonObject& schema)
{
    QJsonObject values;
    for (const auto& item : schema["fields"].toArray())
    {
        const auto field = item.toObject();
        values.insert(field["key"].toString(), field["default"].isUndefined() ? QJsonValue("") : field["default"]);
    }
    return values;
}

bool Input::fieldVisible(const QJsonObject& field, const QJsonObject& values)
{
    const auto expression = field["show_if"].toString();
    return expression.isEmpty() || condition(expression, values);
}

Input::RenderedDeck Input::render(const QJsonObject& schema, const QJsonObject& values)
{
    if (schema["model"].toString() == "coreflood") return renderCoreflood(values);

    RenderedDeck result;
    QHash<QString, QString> substitutions;
    QHash<QString, Rows> tables;
    QJsonObject context = values;
    const auto fields = schema["fields"].toArray();
    for (const auto& item : fields)
    {
        const QJsonObject field = item.toObject();
        const QString key = field["key"].toString();
        const QString type = field["type"].toString();
        if (!fieldVisible(field, values)) continue;
        try
        {
            if (type == "table")
            {
                const auto rows = readRows(field, values.value(key));
                tables.insert(key, rows);
                context.insert(key, !rows.isEmpty());
                substitutions.insert(key, renderTable(field, rows, result.errors));
                substitutions.insert(key + "#rows", QString::number(rows.size()));
            }
            else if (type == "file")
            {
                const QString path = valueText(values.value(key));
                QFile source(path);
                require(source.open(QIODevice::ReadOnly), "Select a readable corner-point include");
                const QRegularExpression nested(R"((?:^|\n)\s*INCLUDE\b)", QRegularExpression::CaseInsensitiveOption);
                require(!nested.match(QString::fromUtf8(source.readAll())).hasMatch(), "Nested INCLUDE dependencies are not supported yet");
                result.geometryFile = path;
                substitutions.insert(key, field["filename"].toString());
            }
            else if (type == "number_list")
                substitutions.insert(key, numberList(field, valueText(values.value(key)), values));
            else if (type != "bool")
                substitutions.insert(key, scalar(field, valueText(values.value(key)), false));
        }
        catch (const std::exception& e)
        {
            result.errors << key + ": " + QString::fromUtf8(e.what());
        }
    }
    validateRelations(fields, tables, values, result.errors);
    if (result.errors.isEmpty())
    {
        try { result.text = renderTemplate(resource(":/opm-input/BlackOil.data.in"), context, substitutions); }
        catch (const std::exception& e) { result.errors << QString::fromUtf8(e.what()); }
    }
    return result;
}

QString Input::writeDeck(const RenderedDeck& deck, const QString& fileName)
{
    if (!deck.errors.isEmpty() || deck.text.isEmpty()) return "Deck has validation errors";
    const auto dir = QFileInfo(fileName).absoluteDir();
    const QString include = dir.filePath("GRID.INC");
    bool copied = false;
    if (!deck.geometryFile.isEmpty())
    {
        if (QFileInfo(deck.geometryFile).canonicalFilePath() != QFileInfo(include).canonicalFilePath())
        {
            if (QFileInfo::exists(include)) return "GRID.INC already exists in the destination";
            if (!QFile::copy(deck.geometryFile, include)) return "Could not copy GRID.INC";
            copied = true;
        }
    }
    QSaveFile file(fileName);
    const auto bytes = deck.text.toUtf8();
    if (!file.open(QIODevice::WriteOnly) || file.write(bytes) != bytes.size() || !file.commit())
    {
        if (copied) QFile::remove(include);
        return "Could not save the deck: " + file.errorString();
    }
    return {};
}
