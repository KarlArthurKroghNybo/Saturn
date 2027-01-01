#include "gpu.hpp"

#include <qdir.h>
#include <qdiriterator.h>
#include <qfile.h>
#include <qregularexpression.h>

#include "config/rootnodes.hpp"
#include "config/serviceconfig.hpp"
#include "sensorslib.hpp"

namespace caelestia::shell::services {

using Qt::StringLiterals::operator""_s;

namespace {

// Existing /sys/class/drm/cardN/device/<name> files
QStringList cardDeviceFiles(const QString& name) {
    static const QRegularExpression k_cardRe(u"^card\\d+$"_s);

    QStringList files;
    QDirIterator it(u"/sys/class/drm"_s, QDir::Dirs | QDir::NoDotAndDotDot);
    while (it.hasNext()) {
        const QString path = it.next();
        if (!k_cardRe.match(it.fileName()).hasMatch()) {
            continue;
        }
        const QString file = path + u"/device/"_s + name;
        if (QFile::exists(file)) {
            files << file;
        }
    }
    return files;
}

QString cleanName(QString s) {
    static const QRegularExpression k_noise(u"\\(R\\)|\\(TM\\)|Graphics"_s, QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression k_spaces(u"\\s+"_s);
    s.replace(k_noise, {});
    s.replace(k_spaces, u" "_s);
    return s.trimmed();
}

QString parseNvidiaName(const QByteArray& out) {
    const QString first = QString::fromUtf8(out).split(u'\n').value(0).trimmed();
    return first.isEmpty() ? QString() : cleanName(first);
}

QString parseGlxinfoName(const QByteArray& out) {
    const QStringList lines = QString::fromUtf8(out).split(u'\n');
    for (const QString& line : lines) {
        const qsizetype idx = line.indexOf(u"Device:");
        if (idx < 0) {
            continue;
        }

        QString rest = line.mid(idx + 7);
        const qsizetype paren = rest.indexOf(u'(');
        if (paren >= 0) {
            rest = rest.left(paren);
        }

        const QString cleaned = cleanName(rest);
        if (!cleaned.isEmpty()) {
            return cleaned;
        }
    }

    return {};
}

QString parseLspciName(const QByteArray& out) {
    static const QRegularExpression k_lineRe(u"vga|3d controller|display"_s, QRegularExpression::CaseInsensitiveOption);

    const QStringList lines = QString::fromUtf8(out).split(u'\n');
    QString match;
    for (const QString& line : lines) {
        if (k_lineRe.match(line).hasMatch()) {
            match = line;
            break;
        }
    }

    if (match.isEmpty()) {
        return {};
    }

    static const QRegularExpression k_bracketRe(u"\\[([^\\]]+)\\][^\\[]*$"_s);
    const auto bracket = k_bracketRe.match(match);
    if (bracket.hasMatch()) {
        return cleanName(bracket.captured(1));
    }

    // Split on a colon followed by whitespace so the PCI slot ("00:02.0") is not
    // mistaken for the class/name separator ("controller: Device").
    static const QRegularExpression k_colonRe(u":\\s+(.+)"_s);
    const auto colon = k_colonRe.match(match);
    if (colon.hasMatch()) {
        return cleanName(colon.captured(1));
    }

    return {};
}

QString parseVulkaninfoName(const QByteArray& out) {
    static const QRegularExpression k_nameRe(u"deviceName\\s*=\\s*([^(\\n]+)"_s);

    auto it = k_nameRe.globalMatch(QString::fromUtf8(out));
    while (it.hasNext()) {
        const QString cleaned = cleanName(it.next().captured(1));
        if (!cleaned.isEmpty() && !cleaned.startsWith(u"llvmpipe"_s)) {
            return cleaned;
        }
    }

    return {};
}

struct NameSource {
    QString program;
    QStringList args;
    QString (*parse)(const QByteArray&);
};

// Name probes in priority order; the first non-empty result wins. Which of them run
// depends on the resolved type.
const std::array<NameSource, 4>& nameSources() {
    static const std::array<NameSource, 4> k_sources = {
        {
            {
                .program = u"nvidia-smi"_s,
                .args = { u"--query-gpu=name"_s, u"--format=csv,noheader"_s },
                .parse = &parseNvidiaName,
            },
            {
                .program = u"glxinfo"_s,
                .args = { u"-B"_s },
                .parse = &parseGlxinfoName,
            },
            {
                .program = u"lspci"_s,
                .args = {},
                .parse = &parseLspciName,
            },
            {
                // Names GPUs that are not on a PCI bus, such as Apple silicon
                .program = u"vulkaninfo"_s,
                .args = { u"--summary"_s },
                .parse = &parseVulkaninfoName,
            },
        },
    };
    return k_sources;
}

// Indices within nameSources(): nvidia-smi, then the driver-agnostic probes.
constexpr int k_nvidiaSource = 0;
constexpr int k_firstGenericSource = 1;

} // namespace

Gpu::Gpu(QObject* parent)
    : TickingService(parent) {
    m_busyFiles = cardDeviceFiles(u"gpu_busy_percent"_s);
    m_agxStatsFile = cardDeviceFiles(u"agx_stats"_s).value(0);

    const auto* svc = caelestia::shell::config::ConfigSingleton::instance()->services();
    m_userType = svc->gpuType();
    QObject::connect(svc, &caelestia::shell::config::ServiceConfig::gpuTypeChanged, this, [this, svc] {
        const GpuType value = svc->gpuType();
        if (value == m_userType) {
            return;
        }
        m_userType = value;
        resolveGpu();
    });

    resolveGpu();
}

GpuType Gpu::type() const {
    return m_type;
}

QString Gpu::name() const {
    return m_name;
}

bool Gpu::detecting() const {
    return m_detecting;
}

qreal Gpu::percentage() const {
    return m_percentage;
}

qreal Gpu::temperature() const {
    return m_temperature;
}

void Gpu::setType(GpuType value) {
    if (value == m_type) {
        return;
    }
    m_type = value;
    if (m_type == GpuType::None) {
        resetUsage();
    }
    emit typeChanged();
}

void Gpu::setName(QString value) {
    if (value == m_name) {
        return;
    }
    m_name = std::move(value);
    emit nameChanged();
}

void Gpu::setDetecting(bool value) {
    if (value == m_detecting) {
        return;
    }
    m_detecting = value;
    emit detectingChanged();
}

void Gpu::setPercentage(qreal value) {
    if (std::abs(value - m_percentage) <= 0.0001) {
        return;
    }
    m_percentage = value;
    emit percentageChanged();
}

void Gpu::setTemperature(qreal value) {
    // NaN never compares equal, so match it explicitly
    if ((qIsNaN(value) && qIsNaN(m_temperature)) || std::abs(value - m_temperature) <= 0.05) {
        return;
    }
    m_temperature = value;
    emit temperatureChanged();
}

void Gpu::tick() {
    if (m_type == GpuType::Generic) {
        if (m_busyFiles.isEmpty() && !m_agxStatsFile.isEmpty()) {
            readAgxUsage();
        } else {
            readGenericUsage();
        }
        readGpuTemperature();
    } else if (m_type == GpuType::Nvidia) {
        startNvidiaUsage();
    } else {
        resetUsage();
    }
}

void Gpu::resolveGpu() {
    // Supersede any chain still in flight so its callbacks cannot write stale state
    const int generation = ++m_generation;

    if (m_userType != GpuType::Auto) {
        setType(m_userType);
    }

    if (m_userType == GpuType::None) {
        setName({});
        setDetecting(false);
        return;
    }

    setName({});
    setDetecting(true);
    tryNameSource(m_userType == GpuType::Generic ? k_firstGenericSource : k_nvidiaSource, generation);
}

int Gpu::probeEnd() const {
    return m_userType == GpuType::Nvidia ? k_firstGenericSource : static_cast<int>(nameSources().size());
}

void Gpu::tryNameSource(int index, int generation) {
    const NameSource& src = nameSources().at(static_cast<std::size_t>(index));
    runProcess(src.program, src.args, [this, index, generation, parse = src.parse](const QByteArray& out) {
        finishNameSource(index, generation, parse(out));
    });
}

void Gpu::finishNameSource(int index, int generation, QString name) {
    if (generation != m_generation) {
        return; // superseded by a newer resolution
    }

    // Under Auto the NVIDIA name probe doubles as the type probe: a non-empty result
    // means an NVIDIA GPU is present and queryable.
    if (m_userType == GpuType::Auto && index == k_nvidiaSource) {
        if (!name.isEmpty())
            setType(GpuType::Nvidia);
        else
            setType(m_busyFiles.isEmpty() && m_agxStatsFile.isEmpty() ? GpuType::None : GpuType::Generic);

        if (m_type == GpuType::None) {
            setName({});
            setDetecting(false);
            return;
        }
    }

    if (!name.isEmpty()) {
        setName(std::move(name));
        setDetecting(false);
        return;
    }

    // Fall through to the next applicable source
    const int next = index + 1;
    if (next < probeEnd()) {
        tryNameSource(next, generation);
    } else {
        setName({});
        setDetecting(false);
    }
}

void Gpu::runProcess(const QString& program, const QStringList& args, std::function<void(const QByteArray&)> callback) {
    auto* proc = new QProcess(this);
    proc->setStandardErrorFile(QProcess::nullDevice());

    // Deliver the result exactly once, then tear the process down. A crash, a missing
    // binary or a failed run yields empty output so the caller can fall through
    // gracefully: only FailedToStart skips finished(), and a crash reports CrashExit there.
    const auto finish = [proc, callback = std::move(callback)](const QByteArray& out) {
        callback(out);
        proc->deleteLater();
    };

    QObject::connect(proc, &QProcess::finished, this, [finish, proc](int code, QProcess::ExitStatus status) {
        const bool ok = status == QProcess::NormalExit && code == 0; // Fail on crashes and non-zero exit codes
        finish(ok ? proc->readAllStandardOutput() : QByteArray());
    });
    QObject::connect(proc, &QProcess::errorOccurred, this, [finish](QProcess::ProcessError err) {
        if (err == QProcess::FailedToStart) {
            finish(QByteArray());
        }
    });

    proc->start(program, args);
}

void Gpu::readGenericUsage() {
    qreal sum = 0.0;
    int count = 0;
    for (const QString& path : std::as_const(m_busyFiles)) {
        QFile f(path);
        if (!f.open(QIODevice::ReadOnly | QIODevice::Text)) {
            continue;
        }
        bool ok = false;
        const qreal v = f.readAll().trimmed().toDouble(&ok);
        f.close();
        if (ok) {
            sum += v;
            ++count;
        }
    }
    setPercentage(count > 0 ? sum / count / 100.0 : 0.0);
}

void Gpu::readAgxUsage() {
    QFile f(m_agxStatsFile);
    if (!f.open(QIODevice::ReadOnly | QIODevice::Text)) {
        return;
    }
    const QByteArray data = f.readAll();

    static const QRegularExpression k_busyRe(u"^busy_ns\\s+(\\d+)$"_s, QRegularExpression::MultilineOption);
    const auto match = k_busyRe.match(QString::fromLatin1(data));
    if (!match.hasMatch()) {
        return;
    }

    const quint64 busyNs = match.captured(1).toULongLong();
    const bool hasBaseline = m_agxTimer.isValid() && busyNs >= m_agxLastBusyNs;
    const qint64 elapsedNs = m_agxTimer.isValid() ? m_agxTimer.nsecsElapsed() : 0;
    const quint64 busyDiff = hasBaseline ? busyNs - m_agxLastBusyNs : 0;
    m_agxTimer.start();
    m_agxLastBusyNs = busyNs;

    if (hasBaseline && elapsedNs > 0) {
        setPercentage(qBound(0.0, static_cast<qreal>(busyDiff) / static_cast<qreal>(elapsedNs), 1.0));
    }
}

void Gpu::startNvidiaUsage() {
    if (m_nvidiaQuerying) {
        return;
    }
    m_nvidiaQuerying = true;
    const int generation = m_generation;
    runProcess(u"nvidia-smi"_s,
        { u"--query-gpu=utilization.gpu,temperature.gpu"_s, u"--format=csv,noheader,nounits"_s },
        [this, generation](const QByteArray& out) {
            m_nvidiaQuerying = false;

            // The type moved out from under the sample, so it no longer describes the GPU
            if (generation != m_generation) {
                return;
            }

            const QList<QByteArray> parts = out.trimmed().split(',');
            if (parts.size() < 2) {
                return;
            }
            bool ok1 = false;
            bool ok2 = false;
            const qreal usage = parts.at(0).trimmed().toDouble(&ok1) / 100.0;
            const qreal temp = parts.at(1).trimmed().toDouble(&ok2);
            if (ok1) {
                setPercentage(usage);
            }
            if (ok2) {
                setTemperature(temp);
            }
        });
}

void Gpu::readGpuTemperature() {
    setTemperature(sensorslib::gpuPciAverageTemp().value_or(qQNaN()));
}

void Gpu::resetUsage() {
    setPercentage(0.0);
    setTemperature(qQNaN());
}

} // namespace caelestia::shell::services
