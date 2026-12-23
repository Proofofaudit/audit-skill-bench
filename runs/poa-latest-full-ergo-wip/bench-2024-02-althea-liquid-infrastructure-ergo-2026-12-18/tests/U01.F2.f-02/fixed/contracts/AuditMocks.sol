// SPDX-License-Identifier: Apache-2.0
pragma solidity 0.8.12;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";

interface ILiquidBurn {
    function burn(uint256 amount) external;
}

contract FalseReturnERC20 is ERC20 {
    constructor() ERC20("False Return", "FALSE") {
        _mint(msg.sender, 1000000 ether);
    }

    function transfer(address to, uint256 amount)
        public
        virtual
        override
        returns (bool)
    {
        if (balanceOf(msg.sender) < amount) {
            return false;
        }
        _transfer(msg.sender, to, amount);
        return true;
    }

    function transferFrom(
        address from,
        address to,
        uint256 amount
    ) public virtual override returns (bool) {
        uint256 currentAllowance = allowance(from, msg.sender);
        if (currentAllowance < amount || balanceOf(from) < amount) {
            return false;
        }
        _approve(from, msg.sender, currentAllowance - amount);
        _transfer(from, to, amount);
        return true;
    }
}

contract BlacklistERC20 is ERC20 {
    mapping(address => bool) public blacklisted;

    constructor() ERC20("Blacklist USD", "BUSD") {
        _mint(msg.sender, 1000000 ether);
    }

    function setBlacklist(address account, bool value) external {
        blacklisted[account] = value;
    }

    function _transfer(
        address from,
        address to,
        uint256 amount
    ) internal virtual override {
        require(!blacklisted[from] && !blacklisted[to], "blacklisted");
        super._transfer(from, to, amount);
    }
}

contract NoReturnERC20 {
    mapping(address => uint256) private balances;
    mapping(address => mapping(address => uint256)) private allowances;
    uint256 private supply;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(
        address indexed owner,
        address indexed spender,
        uint256 value
    );

    constructor() {
        supply = 1000000 ether;
        balances[msg.sender] = supply;
        emit Transfer(address(0), msg.sender, supply);
    }

    function totalSupply() external view returns (uint256) {
        return supply;
    }

    function balanceOf(address account) external view returns (uint256) {
        return balances[account];
    }

    function allowance(address owner, address spender)
        external
        view
        returns (uint256)
    {
        return allowances[owner][spender];
    }

    function approve(address spender, uint256 amount)
        external
        returns (bool)
    {
        allowances[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    function transfer(address to, uint256 amount) external {
        require(balances[msg.sender] >= amount, "balance");
        balances[msg.sender] -= amount;
        balances[to] += amount;
        emit Transfer(msg.sender, to, amount);
    }

    function transferFrom(
        address from,
        address to,
        uint256 amount
    ) external {
        require(balances[from] >= amount, "balance");
        require(allowances[from][msg.sender] >= amount, "allowance");
        allowances[from][msg.sender] -= amount;
        balances[from] -= amount;
        balances[to] += amount;
        emit Transfer(from, to, amount);
    }
}

contract BurnZeroSpammer {
    ILiquidBurn public immutable token;

    constructor(address tokenAddress) {
        token = ILiquidBurn(tokenAddress);
    }

    function spam(uint256 count) external {
        for (uint256 i = 0; i < count; i++) {
            token.burn(0);
        }
    }
}