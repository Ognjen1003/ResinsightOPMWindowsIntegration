#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <shellapi.h>

#include <filesystem>
#include <stdexcept>
#include <string>
#include <system_error>

namespace fs = std::filesystem;

namespace
{
constexpr wchar_t flowPreferences[] = L"Software\\Ceetron\\ResInsight\\RiaPreferencesOpm";

std::wstring modulePath()
{
    std::wstring path(32768, L'\0');
    const DWORD length = GetModuleFileNameW(nullptr, path.data(), static_cast<DWORD>(path.size()));
    if (length == 0 || length == path.size())
        throw std::system_error(GetLastError(), std::system_category(), "Cannot locate launcher");
    path.resize(length);
    return path;
}

std::wstring environmentValue(const wchar_t* name)
{
    const DWORD capacity = GetEnvironmentVariableW(name, nullptr, 0);
    if (!capacity)
        return {};
    std::wstring value(capacity, L'\0');
    const DWORD length = GetEnvironmentVariableW(name, value.data(), capacity);
    value.resize(length);
    return value;
}

void setEnvironment(const wchar_t* name, const std::wstring& value)
{
    if (!SetEnvironmentVariableW(name, value.c_str()))
        throw std::system_error(GetLastError(), std::system_category(), "Cannot set process environment");
}

void requireFile(const fs::path& path)
{
    if (!fs::is_regular_file(path))
        throw std::runtime_error("Missing required file: " + path.string());
}

void writeSetting(HKEY key, const wchar_t* name, const std::wstring& value)
{
    const DWORD bytes = static_cast<DWORD>((value.size() + 1) * sizeof(wchar_t));
    const LSTATUS status = RegSetValueExW(key, name, 0, REG_SZ,
                                         reinterpret_cast<const BYTE*>(value.c_str()), bytes);
    if (status != ERROR_SUCCESS)
        throw std::system_error(status, std::system_category(), "Cannot write ResInsight Flow settings");
}

void configureFlow(const fs::path& flow, const fs::path& mpi, const std::wstring& mpiMode)
{
    HKEY key = nullptr;
    const LSTATUS status = RegCreateKeyExW(HKEY_CURRENT_USER, flowPreferences, 0, nullptr,
                                          0, KEY_QUERY_VALUE | KEY_SET_VALUE, nullptr, &key, nullptr);
    if (status != ERROR_SUCCESS)
        throw std::system_error(status, std::system_category(), "Cannot open ResInsight Flow settings");
    try
    {
        writeSetting(key, L"opmFlowCommand", flow.wstring());
        writeSetting(key, L"mpirunCommand", mpi.wstring());
        writeSetting(key, L"useWsl", L"false");
        if (!mpiMode.empty())
            writeSetting(key, L"useMpi", mpiMode);
        else if (RegQueryValueExW(key, L"useMpi", nullptr, nullptr, nullptr, nullptr) == ERROR_FILE_NOT_FOUND)
            writeSetting(key, L"useMpi", L"false");
    }
    catch (...)
    {
        RegCloseKey(key);
        throw;
    }
    RegCloseKey(key);
}

std::wstring quote(const fs::path& path)
{
    return L"\"" + path.wstring() + L"\"";
}

void startResInsight(const fs::path& application, const fs::path& root, bool openDemo)
{
    const auto demo = root / L"SPE1.rsp";
    std::wstring command = quote(application);
    if (openDemo && fs::is_regular_file(demo))
        command += L" --project " + quote(demo);
    else
        command += L" --startdir " + quote(root / L".");

    STARTUPINFOW startup{};
    startup.cb = sizeof(startup);
    PROCESS_INFORMATION process{};
    if (!CreateProcessW(application.c_str(), command.data(), nullptr, nullptr, FALSE, 0,
                        nullptr, root.c_str(), &startup, &process))
        throw std::system_error(GetLastError(), std::system_category(), "Cannot start ResInsight");
    CloseHandle(process.hThread);
    CloseHandle(process.hProcess);
}
}

int WINAPI wWinMain(HINSTANCE, HINSTANCE, PWSTR, int)
{
    try
    {
        const auto root = fs::path(modulePath()).parent_path();
        const auto integratedBin = root / L"build-integrated" / L"install" / L"bin";
        const auto integratedApplication = integratedBin / L"ResInsight.exe";
        const auto integratedFlow = integratedBin / L"opm-flow" / L"bin" / L"flow.exe";
        const bool integrated = fs::is_regular_file(integratedApplication) && fs::is_regular_file(integratedFlow);
        const auto builtApplication = root / L"build-resinsight" / L"install" / L"bin" / L"ResInsight.exe";
        const auto packagedApplication = root / L"ResInsight" / L"ResInsight-2026.11.1_win64" / L"bin" / L"ResInsight.exe";
        const auto application = integrated ? integratedApplication
                                              : (fs::is_regular_file(builtApplication) ? builtApplication : packagedApplication);
        const auto flow = integrated ? integratedFlow
                                     : root / L"Flow" / L"opm-flow-master-2026-12-04-impi" / L"bin" / L"flow.exe";
        const auto mpiRoot = integrated ? integratedBin / L"opm-flow" / L"IntelMPI" / L"Library"
                                        : root / L"IntelMPI" / L"Library";
        const auto mpiBin = mpiRoot / L"bin";
        const auto mpi = mpiBin / L"mpiexec.exe";
        requireFile(application);
        requireFile(flow);
        requireFile(mpi);
        requireFile(mpiBin / L"impi.dll");

        bool openDemo = true;
        std::wstring mpiMode;
        int argumentCount = 0;
        LPWSTR* arguments = CommandLineToArgvW(GetCommandLineW(), &argumentCount);
        if (!arguments)
            throw std::system_error(GetLastError(), std::system_category(), "Cannot read launcher arguments");
        for (int index = 1; index < argumentCount; ++index)
        {
            const std::wstring option = arguments[index];
            if (option == L"--mpi")
                mpiMode = L"true";
            else if (option == L"--serial")
                mpiMode = L"false";
            else if (option == L"--empty")
                openDemo = false;
            else
            {
                LocalFree(arguments);
                throw std::runtime_error("Available options: --mpi, --serial, --empty");
            }
        }
        LocalFree(arguments);

        setEnvironment(L"I_MPI_ROOT", mpiRoot.wstring());
        setEnvironment(L"PATH", mpiBin.wstring() + L";" + environmentValue(L"PATH"));
        configureFlow(flow, mpi, mpiMode);
        startResInsight(application, root, openDemo);
        return 0;
    }
    catch (const std::exception& error)
    {
        MessageBoxA(nullptr, error.what(), "OPM + ResInsight", MB_OK | MB_ICONERROR);
        return 1;
    }
}
