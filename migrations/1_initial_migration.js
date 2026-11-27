const AidDistribution = artifacts.require("AidDistribution");

module.exports = function (deployer) {
  deployer.deploy(AidDistribution);
};
