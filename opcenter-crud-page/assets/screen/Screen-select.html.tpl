<div class="command-bar-side-panel">
    <button type="button" ng-click="vm.cancel()" class="btn side-panel-button">{{'@@KEY@@.Close' | translate}}</button>
</div>
<div class="side-panel-property-area-body" ng-attr-aria-busy="{{!!vm.busy}}">
    <p role="alert" class="admonition admonition-warning" ng-if="vm.error">{{vm.error}}</p>
    <sit-property-grid ng-if="vm.ready" sit-id="view_form"
                       sit-layout="Vertical"
                       sit-type="Fluid"
                       sit-mode="view"
                       sit-columns="1">
@@PROPERTIES@@
    </sit-property-grid>
</div>
