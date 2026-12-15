using Siemens.SimaticIT.Unified;
using Siemens.SimaticIT.Unified.Common;

namespace Example.MasterData.EquipmentLibrary.MSModel.Commands
{
    public partial class DeleteTestEquipmentHandlerShell : ICommandHandler
    {
        private IUnifiedSdk platform;

        public Response Execute(IUnifiedSdk unifiedSdk, ICommand command)
        {
            platform = unifiedSdk;

            return DeleteTestEquipmentHandler((DeleteTestEquipment)command);
        }

        public global::System.Type GetCommandType()
        {
            return typeof(DeleteTestEquipment);
        }
    }
}
