using System;
using System.Globalization;
using Siemens.SimaticIT.SDK.Diagnostics.Common;
using Siemens.SimaticIT.Unified;
using Siemens.SimaticIT.Unified.Common;
using Siemens.SimaticIT.Unified.Common.Information;
using Example.MasterData.EquipmentLibrary.MSModel.DataModel;
using Example.MasterData.EquipmentLibrary.MSModel.Types;

namespace Example.MasterData.EquipmentLibrary.MSModel.Commands
{
    /// <summary>
    /// 设备台账的业务错误编号。已分配的编号保持稳定，同一原因在各命令中共用。
    /// </summary>
    internal static class EquipmentErrorCodes
    {
        // 身份与请求参数
        internal const int LoginRequired = -1001;
        internal const int MissingId = -1002;
        internal const int InvalidReason = -1003;

        // 设备字段校验
        internal const int MissingRequiredFields = -2001;
        internal const int InvalidStatus = -2002;
        internal const int TextTooLong = -2003;
        internal const int InvalidPrice = -2004;

        // 记录状态、并发与唯一性
        internal const int NotFound = -3001;
        internal const int NotWritable = -3002;
        internal const int VersionConflict = -3003;
        internal const int DuplicateCode = -3004;

        // 查询参数
        internal const int InvalidPagination = -4001;
        internal const int InvalidQueryKey = -4002;
    }

    /// <summary>
    /// 设备写命令共用的校验、字段映射和操作跟踪。
    /// </summary>
    internal static class EquipmentRules
    {
        internal static bool Authenticated(IUnifiedSdk sdk)
        {
            var identity = sdk.Principal?.Identity;
            return identity != null && identity.IsAuthenticated && !string.IsNullOrWhiteSpace(identity.Name);
        }

        internal static bool ValidStatus(string status)
        {
            return status == "0" || status == "1" || status == "2";
        }

        internal static ExecutionError Validate(TestEquipmentRow row, string reason)
        {
            if (string.IsNullOrWhiteSpace(reason) || reason.Length > 255)
            {
                return new ExecutionError(EquipmentErrorCodes.InvalidReason, "请填写操作原因，最多 255 个字符。");
            }

            if (string.IsNullOrWhiteSpace(row.Code) || string.IsNullOrWhiteSpace(row.Name) ||
                string.IsNullOrWhiteSpace(row.Category))
            {
                return new ExecutionError(EquipmentErrorCodes.MissingRequiredFields, "请填写设备编码、名称和类别。");
            }

            if (!ValidStatus(row.Status))
            {
                return new ExecutionError(EquipmentErrorCodes.InvalidStatus, "设备状态必须为 0、1 或 2。");
            }

            var fields = new[] { row.Code, row.Name, row.Category, row.Model, row.Manufacturer, row.Location, row.Remark };
            foreach (var field in fields)
            {
                if (field != null && field.Length > 255)
                {
                    return new ExecutionError(EquipmentErrorCodes.TextTooLong, "设备文本字段不能超过 255 个字符。");
                }
            }

            if (row.PurchasePrice.HasValue)
            {
                var amount = row.PurchasePrice.Value;

                if (amount < -999999999999.999999m || amount > 999999999999.999999m ||
                    decimal.Round(amount, 6) != amount)
                {
                    return new ExecutionError(EquipmentErrorCodes.InvalidPrice, "采购价格最多 12 位整数、6 位小数。");
                }
            }

            return null;
        }

        internal static string Version(ITestEquipment entity)
        {
            var bytes = entity.OptimisticVersion;
            return bytes != null && bytes.Length != 0
                ? Convert.ToBase64String(bytes)
                : "v:" + entity.ConcurrencyVersion.ToString(CultureInfo.InvariantCulture);
        }

        // 保留旧客户端版本校验，新页面使用带偏移量的原始时间戳。
        private static bool IsCurrent(ITestEquipment entity, string token)
        {
            if (string.IsNullOrEmpty(token))
            {
                return false;
            }

            if (!token.StartsWith("t:", StringComparison.Ordinal))
            {
                return String.Equals(token, Version(entity), StringComparison.Ordinal);
            }

            DateTimeOffset expected;
            var value = token.Substring(2);

            if (!value.EndsWith("Z", StringComparison.Ordinal) &&
                (value.Length < 25 || (value[value.Length - 6] != '+' && value[value.Length - 6] != '-')))
            {
                return false;
            }

            return DateTimeOffset.TryParseExact(value,
                new[] { "yyyy-MM-dd'T'HH:mm:ssK", "yyyy-MM-dd'T'HH:mm:ss.FFFFFFFK" },
                CultureInfo.InvariantCulture, DateTimeStyles.None, out expected)
                && expected != default(DateTimeOffset) && expected.Equals(entity.LastUpdatedOn);
        }

        internal static ExecutionError CheckExisting(ITestEquipment entity, string token, string reason)
        {
            if (entity == null || entity.IsDeleted != 0)
            {
                return new ExecutionError(EquipmentErrorCodes.NotFound, "设备不存在。");
            }

            if (entity.IsFrozen || !ValidStatus(entity.Status))
            {
                return new ExecutionError(EquipmentErrorCodes.NotWritable, "设备已冻结或当前状态无效。");
            }

            if (string.IsNullOrWhiteSpace(reason) || reason.Length > 255)
            {
                return new ExecutionError(EquipmentErrorCodes.InvalidReason, "请填写操作原因，最多 255 个字符。");
            }

            if (!IsCurrent(entity, token))
            {
                return new ExecutionError(EquipmentErrorCodes.VersionConflict, "设备已变更，请重新查询。");
            }

            return null;
        }

        internal static TestEquipmentRow Read(ITestEquipment entity)
        {
            return new TestEquipmentRow()
            {
                Id = entity.Id,
                VersionToken = Version(entity),
                Code = entity.Code,
                Name = entity.Name,
                Category = entity.Category,
                Model = entity.Model,
                Manufacturer = entity.Manufacturer,
                Location = entity.Location,
                PurchasePrice = entity.PurchasePrice,
                PurchaseDate = entity.PurchaseDate,
                MaintenanceInterval = entity.MaintenanceInterval,
                LastMaintenanceTime = entity.LastMaintenanceTime,
                Status = entity.Status,
                IsEnabled = entity.IsEnabled,
                Remark = entity.Remark
            };
        }

        internal static void Apply(ITestEquipment entity, TestEquipmentRow row)
        {
            entity.Code = row.Code;
            entity.Name = row.Name;
            entity.Category = row.Category;
            entity.Model = row.Model;
            entity.Manufacturer = row.Manufacturer;
            entity.Location = row.Location;
            entity.PurchasePrice = row.PurchasePrice;
            entity.PurchaseDate = row.PurchaseDate;
            entity.MaintenanceInterval = row.MaintenanceInterval;
            entity.LastMaintenanceTime = row.LastMaintenanceTime;
            entity.Status = row.Status;
            entity.IsEnabled = row.IsEnabled;
            entity.Remark = row.Remark;
        }

        private static string Escape(string value)
        {
            return Uri.EscapeDataString(value ?? "");
        }

        // 此处只记录写请求，最终提交由根事务决定。
        internal static void TraceWrite(IUnifiedSdk sdk, string operation, ITestEquipment entity,
            string previousCode, string previousStatus, string reason)
        {
            var message = String.Format(CultureInfo.InvariantCulture,
                "TestEquipment operation={0} id={1} code={2} previousCode={3} status={4} previousStatus={5} actor={6} utc={7:O} reason={8}",
                operation, entity.Id, Escape(entity.Code), Escape(previousCode), entity.Status,
                previousStatus, Escape(sdk.Principal.Identity.Name), DateTimeOffset.UtcNow, Escape(reason));

            if (!sdk.Tracer.Write("Siemens-SimaticIT-Trace-BusinessLogic", Category.Informational, message))
            {
                throw new InvalidOperationException("写入设备操作日志失败。");
            }
        }
    }
}
